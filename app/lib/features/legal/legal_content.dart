// In-app legal documents (Indonesian).
//
// The copy is structured as plain data so `LegalPage` can render every
// document with the same Fuel layout and tests can assert on the content.
// This is product copy, not legal advice: have the final wording reviewed
// before a public release (see prd.md §12 and implementation-plan.md T4.4).

/// Contact address shown in the legal documents.
const String kLegalContactEmail = 'masrizki87@gmail.com';

/// Date string shown on every legal document.
const String kLegalUpdatedLabel = 'Berlaku dan diperbarui 15 Desember 2026';

class LegalSection {
  const LegalSection({
    required this.heading,
    this.paragraphs = const <String>[],
    this.bullets = const <String>[],
  });

  final String heading;
  final List<String> paragraphs;
  final List<String> bullets;
}

class LegalDocument {
  const LegalDocument({
    required this.id,
    required this.title,
    required this.intro,
    required this.updatedLabel,
    required this.sections,
  });

  /// Route slug, e.g. `privacy` for `/legal/privacy`.
  final String id;

  final String title;
  final String intro;
  final String updatedLabel;
  final List<LegalSection> sections;

  String get pageKeyName => 'legal-$id-page';
}

const List<LegalDocument> kLegalDocuments = <LegalDocument>[
  legalPrivacyDocument,
  legalTermsDocument,
  legalDisclaimerDocument,
  legalLicensesDocument,
];

const LegalDocument legalPrivacyDocument = LegalDocument(
  id: 'privacy',
  title: 'Kebijakan Privasi',
  intro:
      'Kebijakan Privasi ini menjelaskan data apa yang dikumpulkan Kaloriku, '
      'mengapa data tersebut diproses, dengan siapa data dibagikan, dan hak '
      'apa yang kamu miliki sebagai pengguna. Kami berkomitmen mematuhi '
      'Undang-Undang Nomor 27 Tahun 2022 tentang Pelindungan Data Pribadi '
      '(UU PDP) serta menerapkan minimalisasi data.',
  updatedLabel: kLegalUpdatedLabel,
  sections: <LegalSection>[
    LegalSection(
      heading: 'Data yang kami kumpulkan',
      paragraphs: <String>[
        'Kami hanya mengumpulkan data yang diperlukan untuk menjalankan '
            'layanan pencatatan kalori dan gizi:',
      ],
      bullets: <String>[
        'Data akun: alamat email dan ID akun. Bila kamu masuk dengan Google, '
            'kami menerima nama, alamat email, dan foto profil dari Google '
            'sesuai izin yang kamu berikan.',
        'Data profil dan target: jenis kelamin, tanggal lahir (untuk '
            'menghitung umur), tinggi badan, tingkat aktivitas, tujuan berat '
            'badan, serta target kalori dan makronutrien.',
        'Catatan makanan: nama makanan, porsi, kalori, protein, karbohidrat, '
            'lemak, jenis makan, tanggal, sumber catatan (manual, barcode, '
            'atau AI), dan tingkat keyakinan AI bila relevan.',
        'Berat badan: nilai berat dan tanggal pengukuran yang kamu catat.',
        'Makanan custom: nama, nilai gizi, porsi rumah tangga, dan barcode '
            'yang kamu simpan sendiri.',
        'Log kuota teknis: penghitung harian pemakaian fitur AI foto dan '
            'barcode untuk mencegah penyalahgunaan.',
        'Aktivitas fisik: jenis aktivitas, durasi, berat badan saat mencatat, '
            'dan perkiraan kalori yang terbakar.',
        'Foto makanan AI: foto dikirim ke server kami lalu diteruskan ke '
            'Google Gemini hanya untuk menghasilkan estimasi. Foto tidak '
            'disimpan di server, database, maupun log, dan tidak digunakan '
            'untuk melatih model.',
        'Barcode: nomor barcode dikirim untuk pencarian. Bila belum ada di '
            'cache, nomor dicari ke Open Food Facts. Hasilnya dapat disimpan '
            'di katalog bersama tanpa dikaitkan dengan akunmu.',
        'Data analitik dan crash (bila fitur ini diaktifkan): peristiwa '
            'agregat tanpa isi catatan makanan atau teks bebas, serta laporan '
            'error tanpa data pribadi.',
        'Salinan lokal: data disimpan di database perangkat agar aplikasi '
            'dapat dipakai secara offline dan disinkronkan saat online.',
      ],
    ),
    LegalSection(
      heading: 'Tujuan pemrosesan',
      bullets: <String>[
        'Menyediakan layanan: menyimpan profil, target, catatan makanan, '
            'berat badan, aktivitas fisik, dan makanan custom serta '
            'menyinkronkannya antar perangkat milikmu.',
        'Menghitung perkiraan kalori dan makro, termasuk estimasi dari foto '
            'dan pencarian barcode.',
        'Membatasi kuota dan mencegah penyalahgunaan layanan.',
        'Menjaga keamanan akun dan memperbaiki gangguan teknis.',
        'Bila analytics atau crash reporting diaktifkan, memahami cara '
            'aplikasi digunakan dan menangani error tanpa memuat isi diary.',
      ],
    ),
    LegalSection(
      heading: 'Dasar pemrosesan',
      paragraphs: <String>[
        'Berdasarkan UU PDP, kami memproses data pribadimu dengan dasar:',
      ],
      bullets: <String>[
        'Pelaksanaan perjanjian: memproses data yang diperlukan untuk '
            'menyediakan layanan Kaloriku yang kamu gunakan.',
        'Persetujuan: untuk fitur opsional seperti analitik, crash reporting, '
            'atau pengiriman foto ke penyedia AI. Kamu dapat menarik '
            'persetujuan kapan saja.',
        'Kepentingan sah: menjaga keamanan layanan, mencegah penyalahgunaan, '
            'dan menghitung kuota.',
        'Kewajiban hukum: memenuhi permintaan hukum yang berlaku di Indonesia.',
      ],
    ),
    LegalSection(
      heading: 'Pihak ketiga dan prosesor data',
      paragraphs: <String>[
        'Kami tidak menjual data pribadimu. Data hanya dibagikan kepada '
            'penyedia layanan berikut sebatas yang diperlukan:',
      ],
      bullets: <String>[
        'Supabase: database, autentikasi akun, dan Edge Functions. Data '
            'disimpan di infrastruktur Supabase yang kami kelola.',
        'Google Gemini: memproses foto makanan untuk estimasi. Foto dikirim '
            'secara langsung dan tidak disimpan oleh Kaloriku.',
        'Open Food Facts: pencarian informasi produk berdasarkan barcode. '
            'Hanya nomor barcode yang dikirim, tanpa identitas akun.',
        'Cloudflare: hosting aplikasi web (PWA) dan pengiriman aset.',
        'PostHog (bila analytics diaktifkan): peristiwa penggunaan agregat '
            'tanpa nama makanan atau isi catatan.',
        'Sentry (bila crash reporting diaktifkan): laporan error dan jejak '
            'teknis tanpa data pribadi yang dapat diidentifikasi.',
      ],
    ),
    LegalSection(
      heading: 'Retensi data',
      bullets: <String>[
        'Data profil, catatan makanan, berat badan, makanan custom, favorit, '
            'dan hak akun disimpan selama akunmu aktif.',
        'Saat kamu menghapus akun, data yang terkait dengan akun tersebut '
            'dihapus melalui mekanisme cascade. Target penyelesaian adalah '
            'kurang dari 24 jam; salinan cadangan sistem dihapus sesuai siklus '
            'rotasi cadangan.',
        'Log kuota harian disimpan maksimal 90 hari, lalu dihapus otomatis.',
        'Foto makanan AI tidak disimpan dan dibuang setelah respons estimasi '
            'selesai.',
        'Katalog makanan bersama dan cache barcode tidak memuat identitas '
            'pengguna dan tidak terpengaruh saat akun dihapus.',
      ],
    ),
    LegalSection(
      heading: 'Hak pengguna',
      paragraphs: <String>[
        'Sebagai subjek data pribadi, kamu berhak:',
      ],
      bullets: <String>[
        'Mengakses data pribadimu yang kami simpan.',
        'Mengekspor data melalui fitur Ekspor JSON/CSV di halaman Akun.',
        'Memperbaiki data profil, catatan, berat, atau makanan custom yang '
            'tidak akurat.',
        'Menghapus akun dan seluruh data terkait melalui fitur Hapus akun di '
            'aplikasi, atau dengan menghubungi kami.',
        'Menarik persetujuan untuk pemrosesan yang berbasis persetujuan.',
        'Mengajukan keberatan atas pemrosesan atau mengadu kepada otoritas '
            'perlindungan data pribadi yang berwenang di Indonesia.',
      ],
    ),
    LegalSection(
      heading: 'Keamanan data',
      paragraphs: <String>[
        'Kami menerapkan langkah teknis dan organisasi untuk melindungi data, '
            'antara lain Row Level Security (RLS) di database sehingga setiap '
            'pengguna hanya dapat mengakses datanya sendiri, verifikasi token '
            'JWT pada setiap Edge Function, penyimpanan kunci service-role '
            'hanya di sisi server, enkripsi transport HTTPS, serta pembatasan '
            'akses internal. Tidak ada sistem yang sepenuhnya bebas risiko; '
            'jika terjadi kebocoran data yang berdampak, kami akan memberi '
            'tahu sesuai ketentuan hukum yang berlaku.',
      ],
    ),
    LegalSection(
      heading: 'Perubahan kebijakan',
      paragraphs: <String>[
        'Kebijakan ini dapat diperbarui bila ada perubahan fitur, penyedia '
            'layanan, atau ketentuan hukum. Perubahan penting akan diberitahukan '
            'melalui aplikasi atau email sebelum berlaku. Tanggal pembaruan '
            'terbaru selalu tercantum di bagian atas halaman ini.',
      ],
    ),
    LegalSection(
      heading: 'Kontak',
      paragraphs: <String>[
        'Pertanyaan, permintaan akses, atau keluhan terkait privasi dapat '
            'dikirim ke $kLegalContactEmail.',
      ],
    ),
  ],
);

const LegalDocument legalTermsDocument = LegalDocument(
  id: 'terms',
  title: 'Ketentuan Layanan',
  intro:
      'Ketentuan Layanan ini mengatur penggunaan aplikasi Kaloriku, termasuk '
      'aplikasi web (PWA) dan layanan terkait. Dengan membuat akun atau '
      'menggunakan Kaloriku, kamu dianggap telah membaca dan menyetujui '
      'ketentuan ini. Jika tidak setuju, jangan gunakan layanan.',
  updatedLabel: kLegalUpdatedLabel,
  sections: <LegalSection>[
    LegalSection(
      heading: 'Layanan',
      paragraphs: <String>[
        'Kaloriku adalah aplikasi pencatatan kalori dan gizi makanan Indonesia '
            'yang membantu pengguna mencatat asupan makanan, memantau berat '
            'badan, mengelola makanan custom, serta memperoleh perkiraan '
            'kalori dan makro dari database, barcode, atau foto berbasis AI. '
            'Kaloriku bukan layanan medis, bukan alat diagnosis, dan bukan '
            'pengganti konsultasi tenaga kesehatan. Ketentuan lebih rinci '
            'tentang keterbatasan ini diatur dalam halaman Disclaimer.',
      ],
    ),
    LegalSection(
      heading: 'Akun pengguna',
      bullets: <String>[
        'Kamu harus memberikan informasi yang akurat saat mendaftar dan '
            'menjaga kerahasiaan kredensial akunmu.',
        'Kamu bertanggung jawab atas seluruh aktivitas yang terjadi melalui '
            'akunmu, kecuali disebabkan oleh kelalaian kami.',
        'Satu akun ditujukan untuk satu orang. Kamu harus berusia minimal 18 '
            'tahun, atau menggunakan layanan dengan izin dan pengawasan orang '
            'tua/wali.',
        'Kami dapat menangguhkan atau menutup akun yang melanggar ketentuan '
            'ini atau membahayakan layanan dan pengguna lain.',
      ],
    ),
    LegalSection(
      heading: 'Penggunaan yang dilarang',
      bullets: <String>[
        'Mengakses, mengumpulkan, atau menyalin data layanan secara otomatis '
            'tanpa izin tertulis, termasuk scraping atau reverse engineering.',
        'Mengakali, melewati, atau membebani kuota, pembatasan teknis, atau '
            'mekanisme keamanan.',
        'Mengunggah atau mengirim konten yang melanggar hukum, menyesatkan, '
            'mengancam, atau melanggar hak pihak lain.',
        'Menggunakan layanan untuk mengirim malware, menyerang server, atau '
            'mengganggu ketersediaan layanan bagi pengguna lain.',
        'Menggunakan foto atau data orang lain tanpa izin yang sah.',
      ],
    ),
    LegalSection(
      heading: 'Konten pengguna',
      paragraphs: <String>[
        'Kamu tetap memiliki hak atas makanan custom, catatan, dan data lain '
            'yang kamu masukkan. Dengan menggunakan layanan, kamu memberi kami '
            'izin terbatas, non-eksklusif, dan dapat dicabut untuk memproses '
            'data tersebut semata-mata guna menyediakan, menyinkronkan, dan '
            'menampilkan layanan kepadamu. Kamu bertanggung jawab memastikan '
            'data yang dimasukkan akurat dan tidak melanggar hak pihak lain.',
      ],
    ),
    LegalSection(
      heading: 'Kekayaan intelektual dan lisensi pihak ketiga',
      paragraphs: <String>[
        'Nama, desain, kode, dan antarmuka Kaloriku dilindungi hak kekayaan '
            'intelektual. Data gizi dan komponen pihak ketiga yang digunakan '
            'diatur dalam halaman Lisensi & Atribusi serta berkas '
            'THIRD_PARTY_NOTICES.md. Penggunaan data TKPI masih berstatus '
            'working copy dan dapat berubah atau diganti sebelum rilis publik.',
      ],
    ),
    LegalSection(
      heading: 'Batasan tanggung jawab',
      paragraphs: <String>[
        'Layanan disediakan "sebagaimana adanya" dan "sebagaimana tersedia". '
            'Kami berupaya menjaga layanan tetap tersedia dan akurat, tetapi '
            'tidak menjamin bahwa layanan bebas gangguan, bebas error, atau '
            'bahwa perkiraan kalori, makro, dan hasil AI sepenuhnya akurat. '
            'Sejauh diizinkan hukum, kami tidak bertanggung jawab atas '
            'kerugian tidak langsung, kehilangan data akibat perangkat atau '
            'pihak ketiga, atau keputusan kesehatan yang diambil hanya '
            'berdasarkan informasi dari aplikasi. Segala keputusan terkait '
            'kesehatan tetap menjadi tanggung jawabmu setelah berkonsultasi '
            'dengan tenaga kesehatan.',
      ],
    ),
    LegalSection(
      heading: 'Perubahan dan penghentian layanan',
      paragraphs: <String>[
        'Kami dapat menambah, mengubah, atau menghentikan sebagian fitur '
            'untuk perbaikan, keamanan, atau alasan operasional. Perubahan '
            'material akan diberitahukan melalui aplikasi atau email. Kamu '
            'dapat berhenti menggunakan layanan dan menghapus akun kapan saja '
            'melalui fitur Hapus akun.',
      ],
    ),
    LegalSection(
      heading: 'Hukum yang berlaku',
      paragraphs: <String>[
        'Ketentuan ini diatur oleh hukum Republik Indonesia, termasuk UU PDP '
            'dan peraturan terkait lainnya. Sengketa akan diselesaikan secara '
            'musyawarah terlebih dahulu; bila tidak tercapai, diselesaikan '
            'melalui pengadilan yang berwenang di Indonesia.',
      ],
    ),
    LegalSection(
      heading: 'Kontak',
      paragraphs: <String>[
        'Pertanyaan tentang Ketentuan Layanan dapat dikirim ke '
            '$kLegalContactEmail.',
      ],
    ),
  ],
);

const LegalDocument legalDisclaimerDocument = LegalDocument(
  id: 'disclaimer',
  title: 'Disclaimer',
  intro:
      'Halaman ini menjelaskan batas penggunaan informasi gizi, perkiraan '
      'kalori, dan hasil AI di Kaloriku. Bacalah dengan saksama sebelum '
      'mengandalkan angka dari aplikasi untuk keputusan kesehatanmu.',
  updatedLabel: kLegalUpdatedLabel,
  sections: <LegalSection>[
    LegalSection(
      heading: 'Bukan nasihat medis',
      paragraphs: <String>[
        'Kaloriku adalah alat bantu pencatatan dan edukasi gizi, bukan penyedia '
            'layanan kesehatan. Isi aplikasi, termasuk target kalori, '
            'perkiraan makro, dan saran hasil AI, bukan merupakan nasihat '
            'medis, diagnosis, resep, atau rencana pengobatan. Kami bukan '
            'rumah sakit, klinik, dokter, atau ahli gizi berlisensi.',
      ],
    ),
    LegalSection(
      heading: 'Perkiraan dapat tidak akurat',
      bullets: <String>[
        'Nilai kalori dan makro dihitung dari data yang kamu masukkan serta '
            'database komposisi pangan yang dapat memiliki variasi antar '
            'produk, merek, dan cara pengolahan.',
        'Estimasi foto AI menggunakan model pihak ketiga dan dapat keliru '
            'mengenali jenis makanan, bahan, atau ukuran porsi.',
        'Porsi rumah tangga (URT) seperti centong atau gelas adalah perkiraan '
            'yang dapat berbeda dari porsi aktual.',
        'Informasi barcode berasal dari Open Food Facts yang diisi kontributor '
            'publik sehingga dapat tidak lengkap atau tidak sesuai label '
            'kemasan.',
      ],
    ),
    LegalSection(
      heading: 'Konsultasi tenaga kesehatan',
      paragraphs: <String>[
        'Konsultasikan dengan dokter, ahli gizi, atau tenaga kesehatan '
            'berlisensi sebelum mengubah pola makan atau target berat badan, '
            'terutama jika kamu hamil atau menyusui, berusia di bawah 18 '
            'tahun, lansia, memiliki diabetes, penyakit jantung, gangguan '
            'ginjal, gangguan makan, sedang menjalani pengobatan, atau '
            'memiliki kondisi kesehatan khusus lainnya. Jangan menunda atau '
            'menghentikan pengobatan berdasarkan informasi dari aplikasi. '
            'Dalam keadaan darurat, segera hubungi layanan kesehatan '
            'terdekat.',
      ],
    ),
    LegalSection(
      heading: 'Batas aman kalori',
      paragraphs: <String>[
        'Untuk membantu mencegah pembatasan kalori yang berbahaya, Kaloriku '
            'menerapkan batas bawah target harian sebesar 1.200 kkal untuk '
            'perempuan dan 1.500 kkal untuk laki-laki. Batas ini bersifat '
            'umum dan tidak disesuaikan dengan kondisi medis individu. Jangan '
            'mengonsumsi kalori di bawah batas tersebut tanpa pengawasan '
            'tenaga kesehatan. Jika kamu merasa lemas, pusing, atau mengalami '
            'gejala tidak sehat lainnya, hentikan pembatasan kalori dan cari '
            'bantuan medis.',
      ],
    ),
    LegalSection(
      heading: 'Data TKPI working copy',
      paragraphs: <String>[
        'Katalog makanan bawaan pada tahap pengembangan ini memakai salinan '
            'kerja (working copy) Tabel Komposisi Pangan Indonesia (TKPI) '
            'Kementerian Kesehatan RI yang diperoleh dari sumber pihak ketiga. '
            'Data tersebut belum diverifikasi ulang secara menyeluruh, belum '
            'memiliki izin distribusi komersial yang jelas, dan dapat berubah '
            'atau diganti sebelum rilis publik. Kaloriku tidak berafiliasi '
            'dengan, tidak disponsori oleh, dan tidak mendapat dukungan resmi '
            'dari Kemenkes RI. Lihat halaman Lisensi & Atribusi untuk '
            'keterangan lebih lanjut.',
      ],
    ),
    LegalSection(
      heading: 'Tanggung jawab penggunaan',
      paragraphs: <String>[
        'Kamu menggunakan Kaloriku atas kemauan dan tanggung jawab sendiri. '
            'Kami tidak bertanggung jawab atas keputusan atau tindakan yang '
            'diambil berdasarkan informasi di aplikasi. Hubungi kami di '
            '$kLegalContactEmail bila menemukan kesalahan data yang perlu '
            'diperbaiki.',
      ],
    ),
  ],
);

const LegalDocument legalLicensesDocument = LegalDocument(
  id: 'licenses',
  title: 'Lisensi & Atribusi',
  intro:
      'Kaloriku menggunakan data gizi, font, dan perangkat lunak pihak ketiga. '
      'Halaman ini mencantumkan sumber, status lisensi, dan atribusi yang '
      'wajib disebutkan. Catatan lengkap tersedia di berkas '
      'THIRD_PARTY_NOTICES.md pada repositori proyek.',
  updatedLabel: kLegalUpdatedLabel,
  sections: <LegalSection>[
    LegalSection(
      heading: 'TKPI — Tabel Komposisi Pangan Indonesia (Kemenkes RI)',
      paragraphs: <String>[
        'Katalog makanan bawaan (app/assets/catalog/foods_seed.json) '
            'dihasilkan dari salinan kerja data TKPI yang bersumber dari '
            'repositori publik dan situs panganku.org. Lisensi MIT pada '
            'repositori sumber hanya mencakup kode, bukan data komposisi '
            'pangan di dalamnya.',
      ],
      bullets: <String>[
        'Status lisensi: belum jelas / belum dibersihkan untuk redistribusi '
            'komersial.',
        'Data hanya digunakan sebagai working copy pengembangan internal dan '
            'belum untuk distribusi komersial sampai izin tertulis dari '
            'Kemenkes diperoleh atau dataset diganti dengan sumber yang '
            'berlisensi jelas.',
        'Kemenkes RI tidak memberikan dukungan atau afiliasi terhadap Kaloriku.',
        'Tabel foods_global di Supabase remote belum diisi dengan data ini '
            'pada tahap pengembangan saat ini.',
      ],
    ),
    LegalSection(
      heading: 'Estimasi porsi rumah tangga (URT)',
      paragraphs: <String>[
        'Sebagian makanan memiliki tambahan satuan porsi rumah tangga '
            '(misalnya satu centong nasi = 100 g) dari berkas '
            'tools/catalog/urt_overrides.json. Nilai tersebut merupakan '
            'estimasi internal yang dibuat khusus untuk Kaloriku, bukan berasal '
            'dari Kemenkes, dan belum ditinjau oleh ahli gizi. Nilai dapat '
            'disesuaikan sebelum rilis.',
      ],
    ),
    LegalSection(
      heading: 'Open Food Facts',
      paragraphs: <String>[
        'Pencarian barcode memanfaatkan data produk dari Open Food Facts '
            '(openfoodfacts.org) yang tersedia di bawah Open Database License '
            '(ODbL). Atribusi diberikan kepada Open Food Facts dan '
            'kontributornya. Salinan data hasil pencarian dapat disimpan di '
            'tabel foods_global; kewajiban atribusi dan potensi kewajiban '
            'share-alike atas data turunan tersebut akan dievaluasi sebelum '
            'distribusi publik.',
      ],
    ),
    LegalSection(
      heading: 'Font',
      bullets: <String>[
        'Space Grotesk — SIL Open Font License 1.1. Copyright 2020 The Space '
            'Grotesk Project Authors (https://github.com/floriankarsten/'
            'space-grotesk).',
        'Plus Jakarta Sans — SIL Open Font License 1.1.',
        'Teks lisensi OFL disertakan bersama berkas font dan tersedia di '
            'repositori proyek.',
      ],
    ),
    LegalSection(
      heading: 'Flutter, Dart, dan paket open source',
      paragraphs: <String>[
        'Aplikasi dibangun dengan Flutter dan Dart yang dirilis di bawah '
            'lisensi bergaya BSD. Atribusi lisensi Flutter tersedia melalui '
            'registri LICENSES yang dihasilkan Flutter. Paket open source lain '
            'yang digunakan tercantum dalam pubspec.lock beserta lisensinya '
            'masing-masing.',
      ],
    ),
    LegalSection(
      heading: 'Catatan lengkap',
      paragraphs: <String>[
        'Untuk provenance, commit sumber, checksum, dan status lisensi yang '
            'lebih rinci, lihat berkas THIRD_PARTY_NOTICES.md di repositori. '
            'Pertanyaan terkait lisensi dapat dikirim ke $kLegalContactEmail.',
      ],
    ),
  ],
);
