import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/db/db_dates.dart';
import '../../../core/db/db_providers.dart';
import '../../../core/db/enums.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/ui/food_thumbnail.dart';
import '../../../core/ui/motion.dart';
import '../../../core/ui/primary_button.dart';
import '../../foods/food_format.dart';
import '../../foods/food_models.dart';
import '../../foods/presentation/custom_food_page.dart';
import '../../foods/presentation/food_search_page.dart';
import '../../foods/presentation/portion_sheet.dart';
import '../../onboarding/onboarding_providers.dart';
import '../barcode_models.dart';
import '../barcode_providers.dart';
import 'barcode_camera_view.dart';

/// Barcode scan flow (`/catat/scan?meal=<meal>&date=<yyyy-MM-dd>`).
///
/// Camera scanning is available on web and native mobile; the manual 8–14
/// digit input is always available. A successful lookup opens the portion
/// sheet and logs the entry with `EntrySource.barcode`.
class BarcodeScanPage extends ConsumerStatefulWidget {
  const BarcodeScanPage({
    super.key,
    this.initialMeal,
    this.initialDate,
    this.clock,
  });

  final Meal? initialMeal;
  final DateTime? initialDate;
  final DateTime Function()? clock;

  @override
  ConsumerState<BarcodeScanPage> createState() => _BarcodeScanPageState();
}

enum _BarcodeStatus {
  idle,
  loading,
  found,
  notFound,
  quotaExhausted,
  unavailable,
  unauthorized,
  invalid,
}

class _BarcodeScanPageState extends ConsumerState<BarcodeScanPage> {
  static final RegExp _barcodePattern = RegExp(r'^[0-9]{8,14}$');

  final TextEditingController _controller = TextEditingController();
  final FocusNode _inputFocus = FocusNode();

  late Meal _meal;
  late DateTime _day;

  _BarcodeStatus _status = _BarcodeStatus.idle;
  String? _errorText;
  BarcodeFood? _food;
  String _lookupSource = 'off';
  String? _lastBarcode;

  @override
  void initState() {
    super.initState();
    final now = (widget.clock ?? DateTime.now)();
    _meal = widget.initialMeal ?? defaultMealForTime(now);
    _day = dayOnly(widget.initialDate ?? now);
  }

  @override
  void dispose() {
    _controller.dispose();
    _inputFocus.dispose();
    super.dispose();
  }

  bool get _isLoading => _status == _BarcodeStatus.loading;

  void _onInputChanged(String value) {
    if (_status == _BarcodeStatus.loading) return;
    if (_status == _BarcodeStatus.idle && _errorText == null) return;
    setState(() {
      _status = _BarcodeStatus.idle;
      _errorText = null;
      _food = null;
    });
  }

  Future<void> _search([String? rawBarcode]) async {
    if (_isLoading) return;
    final barcode = (rawBarcode ?? _controller.text).trim();
    if (!_barcodePattern.hasMatch(barcode)) {
      setState(() {
        _status = _BarcodeStatus.invalid;
        _errorText = 'Kode barcode harus 8–14 digit angka.';
        _food = null;
      });
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _status = _BarcodeStatus.loading;
      _errorText = null;
      _food = null;
      _lastBarcode = barcode;
    });

    BarcodeLookupResult result;
    try {
      result = await ref.read(barcodeServiceProvider).lookup(barcode);
    } on Object catch (error) {
      debugPrint('BarcodeScan: lookup failed: $error');
      result = const BarcodeUnavailable();
    }
    if (!mounted) return;

    switch (result) {
      case final BarcodeFound found:
        await _cacheFood(found.food);
        if (!mounted) return;
        setState(() {
          _status = _BarcodeStatus.found;
          _food = found.food;
          _lookupSource = found.source;
        });
        await _openPortion(found.food);
      case BarcodeNotFound():
        setState(() => _status = _BarcodeStatus.notFound);
      case BarcodeQuotaExhausted():
        setState(() => _status = _BarcodeStatus.quotaExhausted);
      case BarcodeInvalidBarcode():
        setState(() {
          _status = _BarcodeStatus.invalid;
          _errorText = 'Kode barcode tidak valid.';
        });
      case BarcodeUnauthorized():
        setState(() => _status = _BarcodeStatus.unauthorized);
      case BarcodeUnavailable():
        setState(() => _status = _BarcodeStatus.unavailable);
    }
  }

  Future<void> _cacheFood(BarcodeFood food) async {
    try {
      final db = ref.read(appDatabaseProvider);
      await db.foodDao.upsertGlobalFoods([food.toCompanion()]);
    } on Object catch (error) {
      debugPrint('BarcodeScan: local cache upsert failed: $error');
    }
  }

  Future<void> _openPortion(BarcodeFood food) async {
    final userId = ref.read(currentUserIdProvider);
    if (userId == null) return;

    final result = await showPortionSheet(
      context,
      userId: userId,
      food: food.toFoodItem(),
      initialMeal: _meal,
      loggedDate: _day,
      source: EntrySource.barcode,
    );
    if (!mounted || result == null || result.deleted) return;

    final entry = result.entry;
    if (entry == null) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(
          '${entry.nameSnapshot} ${entryPortionText(entry)} ditambahkan',
        ),
      ),
    );
    Navigator.of(context).maybePop();
  }

  void _scanAnother() {
    _controller.clear();
    setState(() {
      _status = _BarcodeStatus.idle;
      _errorText = null;
      _food = null;
      _lastBarcode = null;
    });
    _inputFocus.requestFocus();
  }

  void _onBarcodeDetected(String raw) {
    if (_isLoading || _status == _BarcodeStatus.found) return;
    if (!_barcodePattern.hasMatch(raw)) return;
    _controller.value = TextEditingValue(
      text: raw,
      selection: TextSelection.collapsed(offset: raw.length),
    );
    _search(raw);
  }

  void _openCustomFood() {
    final barcode = (_lastBarcode ?? _controller.text).trim();
    final uri = Uri(
      path: '/catat/custom',
      queryParameters: barcode.isEmpty ? null : {'barcode': barcode},
    );
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.push(uri.toString());
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            CustomFoodPage(initialBarcode: barcode.isEmpty ? null : barcode),
      ),
    );
  }

  void _openManualSearch() {
    final uri = Uri(
      path: '/catat/cari',
      queryParameters: {'meal': _meal.name, 'date': dayKey(_day)},
    );
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.push(uri.toString());
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FoodSearchPage(initialMeal: _meal, initialDate: _day),
      ),
    );
  }

  String _servingsText(List<FoodServing> servings) {
    if (servings.isEmpty) return 'Belum ada porsi rumah tangga';
    return servings
        .map((s) => '1 ${s.label} = ${formatGrams(s.grams)}')
        .join(' · ');
  }

  String _sourceText() {
    if (_lookupSource == 'cache') return 'Sumber: cache';
    return 'Sumber: Open Food Facts';
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final userId = ref.watch(currentUserIdProvider);
    final cameraSupported = ref.watch(barcodeCameraSupportedProvider);

    return Scaffold(
      key: const Key('barcode-page'),
      backgroundColor: palette.background,
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: userId == null
                ? _buildSignedOut(context)
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 20, 32),
                    children: [
                      _buildHeader(context),
                      const SizedBox(height: AppSpacing.md),
                      if (cameraSupported &&
                          _status != _BarcodeStatus.found) ...[
                        BarcodeCameraView(
                          key: const Key('barcode-camera-view'),
                          onDetected: _onBarcodeDetected,
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        _caption(
                          context,
                          'Arahkan kamera ke barcode produk, atau ketik '
                          'kodenya di bawah.',
                        ),
                      ] else if (!cameraSupported) ...[
                        const BarcodeCameraUnavailable(
                          key: Key('barcode-camera-unavailable'),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        _caption(
                          context,
                          'Ketik kode 8–14 digit yang tertera di kemasan.',
                        ),
                      ],
                      const SizedBox(height: 20),
                      Text(
                        'Kode barcode',
                        style: AppTypography.sectionLabelStyle(
                          palette.textSecondary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      _buildInput(context),
                      if (_errorText != null) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          _errorText!,
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: 12,
                            height: 16 / 12,
                            fontWeight: FontWeight.w600,
                            color: palette.danger,
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.md),
                      PrimaryButton(
                        key: const Key('barcode-search-button'),
                        label: _isLoading ? 'Mencari…' : 'Cari produk',
                        icon: _isLoading ? null : Icons.search_rounded,
                        onPressed: _isLoading ? null : _search,
                      ),
                      if (_isLoading) ...[
                        const SizedBox(height: AppSpacing.md),
                        Row(
                          key: const Key('barcode-loading'),
                          children: [
                            // Sweep bar only exists while the lookup is in
                            // flight and is unmounted as soon as it settles.
                            ScanSweepBar(
                              color: palette.primaryText,
                              width: 44,
                              height: 8,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            _caption(context, 'Mencari produk…'),
                          ],
                        ),
                      ],
                      const SizedBox(height: 20),
                      ..._buildResult(context),
                      const SizedBox(height: AppSpacing.xl),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _caption(BuildContext context, String text) {
    final palette = context.palette;
    return Text(
      text,
      style: TextStyle(
        fontFamily: AppTypography.fontFamily,
        fontSize: 13,
        height: 18 / 13,
        fontWeight: FontWeight.w500,
        color: palette.textSecondary,
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final palette = context.palette;
    return Row(
      children: [
        IconButton(
          key: const Key('barcode-back'),
          tooltip: 'Kembali',
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).maybePop(),
          color: palette.textPrimary,
          padding: const EdgeInsets.all(8),
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          visualDensity: VisualDensity.compact,
        ),
        const SizedBox(width: AppSpacing.xs),
        Expanded(
          child: Text(
            'Scan barcode',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.h1Style(palette.textPrimary),
          ),
        ),
      ],
    );
  }

  Widget _buildSignedOut(BuildContext context) {
    final palette = context.palette;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 20, 32),
      children: [
        _buildHeader(context),
        const SizedBox(height: 110),
        Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: palette.surface,
                  border: Border.all(color: palette.outline),
                ),
                child: Icon(Icons.lock_outline, color: palette.primaryText),
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                'Sesi berakhir',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AppTypography.displayFontFamily,
                  fontSize: 22,
                  height: 26 / 22,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.4,
                  color: palette.textPrimary,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Silakan masuk lagi untuk scan barcode.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: 15,
                  height: 22 / 15,
                  fontWeight: FontWeight.w500,
                  color: palette.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildInput(BuildContext context) {
    final palette = context.palette;
    final hasError = _errorText != null;
    final borderColor = hasError ? palette.danger : palette.textPrimary;
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor, width: 2),
      ),
      child: Row(
        children: [
          Icon(
            Icons.qr_code_2_rounded,
            size: 22,
            color: hasError ? palette.danger : palette.textPrimary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              key: const Key('barcode-input'),
              controller: _controller,
              focusNode: _inputFocus,
              enabled: !_isLoading,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              maxLength: 14,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(14),
              ],
              onChanged: _onInputChanged,
              onSubmitted: (_) => _search(),
              cursorColor: palette.textPrimary,
              cursorWidth: 1.6,
              style: TextStyle(
                fontFamily: AppTypography.displayFontFamily,
                fontSize: 18,
                height: 22 / 18,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
                color: palette.textPrimary,
                fontFeatures: AppTypography.tabularFigures,
              ),
              decoration: InputDecoration(
                isDense: true,
                filled: false,
                contentPadding: EdgeInsets.zero,
                counterText: '',
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                errorBorder: InputBorder.none,
                focusedErrorBorder: InputBorder.none,
                hintText: 'Masukkan 8–14 digit',
                hintStyle: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: 15,
                  height: 20 / 15,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0,
                  color: palette.textSecondary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildResult(BuildContext context) {
    final palette = context.palette;
    final food = _food;

    switch (_status) {
      case _BarcodeStatus.idle:
      case _BarcodeStatus.loading:
      case _BarcodeStatus.invalid:
        return const [];
      case _BarcodeStatus.found:
        if (food == null) return const [];
        return [
          FadeSlideIn(
            child: Container(
              key: const Key('barcode-product-card'),
              padding: const EdgeInsets.all(AppSpacing.lg),
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: palette.outline),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FoodThumbnail(
                        name: food.name,
                        category: food.category,
                        imageUrl: food.imageUrl,
                        size: 56,
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              food.name,
                              key: const Key('barcode-product-name'),
                              style: TextStyle(
                                fontFamily: AppTypography.displayFontFamily,
                                fontSize: 22,
                                height: 26 / 22,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.5,
                                color: palette.textPrimary,
                              ),
                            ),
                            if (food.brand != null) ...[
                              const SizedBox(height: 2),
                              Text(
                                food.brand!,
                                key: const Key('barcode-product-brand'),
                                style: TextStyle(
                                  fontFamily: AppTypography.fontFamily,
                                  fontSize: 13,
                                  height: 18 / 13,
                                  fontWeight: FontWeight.w500,
                                  color: palette.textSecondary,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '${formatKcal(food.kcal100g)} / 100 g',
                      key: const Key('barcode-product-kcal'),
                      style: AppTypography.h1Style(palette.primaryText)
                          .copyWith(fontFeatures: AppTypography.tabularFigures),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'P ${formatQuantity(food.protein100g)} g · '
                    'K ${formatQuantity(food.carb100g)} g · '
                    'L ${formatQuantity(food.fat100g)} g',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: 13,
                      height: 18 / 13,
                      fontWeight: FontWeight.w500,
                      color: palette.textSecondary,
                      fontFeatures: AppTypography.tabularFigures,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Container(height: 1, color: palette.outline),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    _servingsText(food.servings),
                    key: const Key('barcode-product-servings'),
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: 13,
                      height: 18 / 13,
                      fontWeight: FontWeight.w500,
                      color: palette.textSecondary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        border: Border.all(color: palette.textPrimary),
                      ),
                      child: Text(
                        _sourceText(),
                        key: const Key('barcode-product-source'),
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: 11,
                          height: 14 / 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.3,
                          color: palette.textPrimary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  PrimaryButton(
                    key: const Key('barcode-open-portion'),
                    label: 'Pilih porsi',
                    icon: Icons.restaurant_menu_rounded,
                    onPressed: () => _openPortion(food),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  OutlinedButton.icon(
                    key: const Key('barcode-scan-again'),
                    onPressed: _scanAnother,
                    icon: const Icon(Icons.qr_code_scanner_rounded, size: 20),
                    label: const Text('Scan produk lain'),
                  ),
                ],
              ),
            ),
          ),
        ];
      case _BarcodeStatus.notFound:
        return [
          Container(
            key: const Key('barcode-not-found'),
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: palette.outline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: palette.outline),
                    ),
                    child: Icon(
                      Icons.search_off_rounded,
                      color: palette.primaryText,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Produk belum ada di database',
                  style: TextStyle(
                    fontFamily: AppTypography.displayFontFamily,
                    fontSize: 20,
                    height: 24 / 20,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.4,
                    color: palette.textPrimary,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.xs),
                _caption(
                  context,
                  'Kamu bisa menambahkannya sebagai makanan sendiri.',
                ),
                const SizedBox(height: AppSpacing.lg),
                PrimaryButton(
                  key: const Key('barcode-add-custom'),
                  label: 'Tambah sebagai makanan custom',
                  icon: Icons.add_rounded,
                  onPressed: _openCustomFood,
                ),
              ],
            ),
          ),
        ];
      case _BarcodeStatus.quotaExhausted:
        return [
          _InfoPanel(
            key: const Key('barcode-quota-exhausted'),
            icon: Icons.hourglass_empty_rounded,
            message:
                'Kuota scan hari ini habis. Coba lagi besok atau cari '
                'manual.',
            action: PrimaryButton(
              key: const Key('barcode-search-manual'),
              label: 'Cari manual',
              icon: Icons.search_rounded,
              onPressed: _openManualSearch,
            ),
          ),
        ];
      case _BarcodeStatus.unavailable:
        return [
          _InfoPanel(
            key: const Key('barcode-unavailable'),
            icon: Icons.cloud_off_outlined,
            message: 'Gagal memeriksa produk. Coba lagi atau cari manual.',
            action: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PrimaryButton(
                  key: const Key('barcode-retry'),
                  label: 'Coba lagi',
                  icon: Icons.refresh_rounded,
                  onPressed: () => _search(_lastBarcode),
                ),
                const SizedBox(height: AppSpacing.xs),
                TextButton(
                  key: const Key('barcode-search-manual'),
                  onPressed: _openManualSearch,
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  child: const Text('Cari manual'),
                ),
              ],
            ),
          ),
        ];
      case _BarcodeStatus.unauthorized:
        return [
          _InfoPanel(
            key: const Key('barcode-unauthorized'),
            icon: Icons.lock_outline,
            message: 'Sesi berakhir. Silakan masuk lagi untuk scan barcode.',
            action: TextButton(
              key: const Key('barcode-search-manual'),
              onPressed: _openManualSearch,
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              child: const Text('Cari manual'),
            ),
          ),
        ];
    }
  }
}

class _InfoPanel extends StatelessWidget {
  const _InfoPanel({
    super.key,
    required this.icon,
    required this.message,
    required this.action,
  });

  final IconData icon;
  final String message;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: palette.outline),
              ),
              child: Icon(icon, color: palette.primaryText),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: 15,
              height: 22 / 15,
              fontWeight: FontWeight.w500,
              color: palette.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          action,
        ],
      ),
    );
  }
}
