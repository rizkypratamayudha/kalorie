import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

/// Where the user wants to get a food photo from.
enum FoodImageSource { camera, gallery }

/// Thin seam around `image_picker` so widget tests do not touch plugins.
abstract interface class FoodImagePicker {
  Future<Uint8List?> pick(FoodImageSource source);
}

class ImagePickerFoodImagePicker implements FoodImagePicker {
  ImagePickerFoodImagePicker([ImagePicker? picker])
    : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<Uint8List?> pick(FoodImageSource source) async {
    final file = await _picker.pickImage(
      source: switch (source) {
        FoodImageSource.camera => ImageSource.camera,
        FoodImageSource.gallery => ImageSource.gallery,
      },
    );
    if (file == null) return null;
    return file.readAsBytes();
  }
}
