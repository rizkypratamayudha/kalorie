// Public legal documents (Indonesian) for the landing site.
//
// Adapted from app/lib/features/legal/legal_content.dart — keep the substance
// in sync with the in-app legal pages. The TKPI working-copy caveat must stay
// until written permission from Kemenkes is obtained or the dataset is replaced
// (see THIRD_PARTY_NOTICES.md). This is product copy, not legal advice: have the
// final wording reviewed before a public release.

import { siteConfig } from '../config';

const contact = siteConfig.contactEmail;
const updatedLabel = siteConfig.legalUpdatedLabel;

export const legalSlugs = ['privasi', 'ketentuan', 'disclaimer', 'lisensi'] as const;

export type LegalSlug = (typeof legalSlugs)[number];

export interface LegalCallout {
  title: string;
  text: string;
}

export interface LegalSection {
  id: string;
  heading: string;
  paragraphs?: readonly string[];
  bullets?: readonly string[];
}

export interface LegalDocument {
  /** Route on the landing site, e.g. `/privasi`. */
  slug: LegalSlug;
  /** Document id used by the in-app legal content (`privacy`, `terms`, ...). */
  appId: 'privacy' | 'terms' | 'disclaimer' | 'licenses';
  title: string;
  metaTitle: string;
  metaDescription: string;
  intro: string;
  updatedLabel: string;
  callout?: LegalCallout;
  sections: readonly LegalSection[];
}

const privacyDocument: LegalDocument = {
  slug: 'privasi',
  appId: 'privacy',
  title: 'Kebijakan Privasi',
  metaTitle: 'Kebijakan Privasi — Kaloriku',
  metaDescription:
    'Kebijakan Privasi Kaloriku: data yang dikumpulkan, tujuan pemrosesan, pihak ketiga, retensi, keamanan, dan hak pengguna atas data pribadi.',
  intro:
    'Kebijakan Privasi ini menjelaskan data apa yang dikumpulkan Kaloriku, mengapa data tersebut diproses, dengan siapa data dibagikan, dan hak apa yang kamu miliki sebagai pengguna. Kami berkomitmen mematuhi Undang-Undang Nomor 27 Tahun 2022 tentang Pelindungan Data Pribadi (UU PDP) serta menerapkan minimalisasi data.',
  updatedLabel,
  sections: [
    {
      id: 'data-yang-kami-kumpulkan',
      heading: 'Data yang kami kumpulkan',
      paragraphs: [
        'Kami hanya mengumpulkan data yang diperlukan untuk menjalankan layanan pencatatan kalori dan gizi:',
      ],
      bullets: [
        'Data akun: alamat email dan ID akun. Bila kamu masuk dengan Google, kami menerima nama, alamat email, dan foto profil dari Google sesuai izin yang kamu berikan.',
        'Data profil dan target: jenis kelamin, tanggal lahir (untuk menghitung umur), tinggi badan, tingkat aktivitas, tujuan berat badan, serta target kalori dan makronutrien.',
        'Catatan makanan: nama makanan, porsi, kalori, protein, karbohidrat, lemak, jenis makan, tanggal, sumber catatan (manual, barcode, atau AI), dan tingkat keyakinan AI bila relevan.',
        'Berat badan: nilai berat dan tanggal pengukuran yang kamu catat.',
        'Makanan custom: nama, nilai gizi, porsi rumah tangga, dan barcode yang kamu simpan sendiri.',
        'Log kuota teknis: penghitung harian pemakaian fitur AI foto dan barcode untuk mencegah penyalahgunaan.',
        'Aktivitas fisik: jenis aktivitas, durasi, berat badan saat mencatat, dan perkiraan kalori yang terbakar.',
        'Foto makanan AI: foto dikirim ke server kami lalu diteruskan ke Google Gemini hanya untuk menghasilkan estimasi. Foto tidak disimpan di server, database, maupun log, dan tidak digunakan untuk melatih model.',
        'Barcode: nomor barcode dikirim untuk pencarian. Bila belum ada di cache, nomor dicari ke Open Food Facts. Hasilnya dapat disimpan di katalog bersama tanpa dikaitkan dengan akunmu.',
        'Data analitik dan crash (bila fitur ini diaktifkan): peristiwa agregat tanpa isi catatan makanan atau teks bebas, serta laporan error tanpa data pribadi.',
        'Salinan lokal: data disimpan di database perangkat agar aplikasi dapat dipakai secara offline dan disinkronkan saat online.',
      ],
    },
    {
      id: 'tujuan-pemrosesan',
      heading: 'Tujuan pemrosesan',
      bullets: [
        'Menyediakan layanan: menyimpan profil, target, catatan makanan, berat badan, aktivitas fisik, dan makanan custom serta menyinkronkannya antar perangkat milikmu.',
        'Menghitung perkiraan kalori dan makro, termasuk estimasi dari foto dan pencarian barcode.',
        'Membatasi kuota dan mencegah penyalahgunaan layanan.',
        'Menjaga keamanan akun dan memperbaiki gangguan teknis.',
        'Bila analytics atau crash reporting diaktifkan, memahami cara aplikasi digunakan dan menangani error tanpa memuat isi diary.',
      ],
    },
    {
      id: 'dasar-pemrosesan',
      heading: 'Dasar pemrosesan',
      paragraphs: ['Berdasarkan UU PDP, kami memproses data pribadimu dengan dasar:'],
      bullets: [
        'Pelaksanaan perjanjian: memproses data yang diperlukan untuk menyediakan layanan Kaloriku yang kamu gunakan.',
        'Persetujuan: untuk fitur opsional seperti analitik, crash reporting, atau pengiriman foto ke penyedia AI. Kamu dapat menarik persetujuan kapan saja.',
        'Kepentingan sah: menjaga keamanan layanan, mencegah penyalahgunaan, dan menghitung kuota.',
        'Kewajiban hukum: memenuhi permintaan hukum yang berlaku di Indonesia.',
      ],
    },
    {
      id: 'pihak-ketiga-dan-prosesor-data',
      heading: 'Pihak ketiga dan prosesor data',
      paragraphs: [
        'Kami tidak menjual data pribadimu. Data hanya dibagikan kepada penyedia layanan berikut sebatas yang diperlukan:',
      ],
      bullets: [
        'Supabase: database, autentikasi akun, dan Edge Functions. Data disimpan di infrastruktur Supabase yang kami kelola.',
        'Google Gemini: memproses foto makanan untuk estimasi. Foto dikirim secara langsung dan tidak disimpan oleh Kaloriku.',
        'Open Food Facts: pencarian informasi produk berdasarkan barcode. Hanya nomor barcode yang dikirim, tanpa identitas akun.',
        'Cloudflare: hosting situs dan aplikasi web serta pengiriman aset.',
        'PostHog (bila analytics diaktifkan): peristiwa penggunaan agregat tanpa nama makanan atau isi catatan.',
        'Sentry (bila crash reporting diaktifkan): laporan error dan jejak teknis tanpa data pribadi yang dapat diidentifikasi.',
      ],
    },
    {
      id: 'retensi-data',
      heading: 'Retensi data',
      bullets: [
        'Data profil, catatan makanan, berat badan, makanan custom, favorit, dan hak akun disimpan selama akunmu aktif.',
        'Saat kamu menghapus akun, data yang terkait dengan akun tersebut dihapus melalui mekanisme cascade. Target penyelesaian adalah kurang dari 24 jam; salinan cadangan sistem dihapus sesuai siklus rotasi cadangan.',
        'Log kuota harian disimpan maksimal 90 hari, lalu dihapus otomatis.',
        'Foto makanan AI tidak disimpan dan dibuang setelah respons estimasi selesai.',
        'Katalog makanan bersama dan cache barcode tidak memuat identitas pengguna dan tidak terpengaruh saat akun dihapus.',
      ],
    },
    {
      id: 'hak-pengguna',
      heading: 'Hak pengguna',
      paragraphs: ['Sebagai subjek data pribadi, kamu berhak:'],
      bullets: [
        'Mengakses data pribadimu yang kami simpan.',
        'Mengekspor data melalui fitur Ekspor JSON/CSV di halaman Akun.',
        'Memperbaiki data profil, catatan, berat, atau makanan custom yang tidak akurat.',
        'Menghapus akun dan seluruh data terkait melalui fitur Hapus akun di aplikasi, atau dengan menghubungi kami.',
        'Menarik persetujuan untuk pemrosesan yang berbasis persetujuan.',
        'Mengajukan keberatan atas pemrosesan atau mengadu kepada otoritas perlindungan data pribadi yang berwenang di Indonesia.',
      ],
    },
    {
      id: 'keamanan-data',
      heading: 'Keamanan data',
      paragraphs: [
        'Kami menerapkan langkah teknis dan organisasi untuk melindungi data, antara lain Row Level Security (RLS) di database sehingga setiap pengguna hanya dapat mengakses datanya sendiri, verifikasi token JWT pada setiap Edge Function, penyimpanan kunci service-role hanya di sisi server, enkripsi transport HTTPS, serta pembatasan akses internal. Tidak ada sistem yang sepenuhnya bebas risiko; jika terjadi kebocoran data yang berdampak, kami akan memberi tahu sesuai ketentuan hukum yang berlaku.',
      ],
    },
    {
      id: 'perubahan-kebijakan',
      heading: 'Perubahan kebijakan',
      paragraphs: [
        'Kebijakan ini dapat diperbarui bila ada perubahan fitur, penyedia layanan, atau ketentuan hukum. Perubahan penting akan diberitahukan melalui aplikasi atau email sebelum berlaku. Tanggal pembaruan terbaru selalu tercantum di bagian atas halaman ini.',
      ],
    },
    {
      id: 'kontak',
      heading: 'Kontak',
      paragraphs: [
        `Pertanyaan, permintaan akses, atau keluhan terkait privasi dapat dikirim ke ${contact}.`,
      ],
    },
  ],
};

const termsDocument: LegalDocument = {
  slug: 'ketentuan',
  appId: 'terms',
  title: 'Ketentuan Layanan',
  metaTitle: 'Ketentuan Layanan — Kaloriku',
  metaDescription:
    'Ketentuan penggunaan aplikasi Kaloriku: akun, penggunaan yang dilarang, konten pengguna, kekayaan intelektual, batasan tanggung jawab, dan hukum yang berlaku.',
  intro:
    'Ketentuan Layanan ini mengatur penggunaan aplikasi Kaloriku, termasuk aplikasi web dan layanan terkait. Dengan membuat akun atau menggunakan Kaloriku, kamu dianggap telah membaca dan menyetujui ketentuan ini. Jika tidak setuju, jangan gunakan layanan.',
  updatedLabel,
  sections: [
    {
      id: 'layanan',
      heading: 'Layanan',
      paragraphs: [
        'Kaloriku adalah aplikasi pencatatan kalori dan gizi makanan Indonesia yang membantu pengguna mencatat asupan makanan, memantau berat badan, mengelola makanan custom, serta memperoleh perkiraan kalori dan makro dari database, barcode, atau foto berbasis AI. Kaloriku bukan layanan medis, bukan alat diagnosis, dan bukan pengganti konsultasi tenaga kesehatan. Ketentuan lebih rinci tentang keterbatasan ini diatur dalam halaman Disclaimer.',
      ],
    },
    {
      id: 'akun-pengguna',
      heading: 'Akun pengguna',
      bullets: [
        'Kamu harus memberikan informasi yang akurat saat mendaftar dan menjaga kerahasiaan kredensial akunmu.',
        'Kamu bertanggung jawab atas seluruh aktivitas yang terjadi melalui akunmu, kecuali disebabkan oleh kelalaian kami.',
        'Satu akun ditujukan untuk satu orang. Kamu harus berusia minimal 18 tahun, atau menggunakan layanan dengan izin dan pengawasan orang tua/wali.',
        'Kami dapat menangguhkan atau menutup akun yang melanggar ketentuan ini atau membahayakan layanan dan pengguna lain.',
      ],
    },
    {
      id: 'penggunaan-yang-dilarang',
      heading: 'Penggunaan yang dilarang',
      bullets: [
        'Mengakses, mengumpulkan, atau menyalin data layanan secara otomatis tanpa izin tertulis, termasuk scraping atau reverse engineering.',
        'Mengakali, melewati, atau membebani kuota, pembatasan teknis, atau mekanisme keamanan.',
        'Mengunggah atau mengirim konten yang melanggar hukum, menyesatkan, mengancam, atau melanggar hak pihak lain.',
        'Menggunakan layanan untuk mengirim malware, menyerang server, atau mengganggu ketersediaan layanan bagi pengguna lain.',
        'Menggunakan foto atau data orang lain tanpa izin yang sah.',
      ],
    },
    {
      id: 'konten-pengguna',
      heading: 'Konten pengguna',
      paragraphs: [
        'Kamu tetap memiliki hak atas makanan custom, catatan, dan data lain yang kamu masukkan. Dengan menggunakan layanan, kamu memberi kami izin terbatas, non-eksklusif, dan dapat dicabut untuk memproses data tersebut semata-mata guna menyediakan, menyinkronkan, dan menampilkan layanan kepadamu. Kamu bertanggung jawab memastikan data yang dimasukkan akurat dan tidak melanggar hak pihak lain.',
      ],
    },
    {
      id: 'kekayaan-intelektual-dan-lisensi-pihak-ketiga',
      heading: 'Kekayaan intelektual dan lisensi pihak ketiga',
      paragraphs: [
        'Nama, desain, kode, dan antarmuka Kaloriku dilindungi hak kekayaan intelektual. Data gizi dan komponen pihak ketiga yang digunakan diatur dalam halaman Lisensi & Atribusi serta berkas THIRD_PARTY_NOTICES.md. Penggunaan data TKPI masih berstatus working copy dan dapat berubah atau diganti sebelum rilis publik.',
      ],
    },
    {
      id: 'batasan-tanggung-jawab',
      heading: 'Batasan tanggung jawab',
      paragraphs: [
        'Layanan disediakan "sebagaimana adanya" dan "sebagaimana tersedia". Kami berupaya menjaga layanan tetap tersedia dan akurat, tetapi tidak menjamin bahwa layanan bebas gangguan, bebas error, atau bahwa perkiraan kalori, makro, dan hasil AI sepenuhnya akurat. Sejauh diizinkan hukum, kami tidak bertanggung jawab atas kerugian tidak langsung, kehilangan data akibat perangkat atau pihak ketiga, atau keputusan kesehatan yang diambil hanya berdasarkan informasi dari aplikasi. Segala keputusan terkait kesehatan tetap menjadi tanggung jawabmu setelah berkonsultasi dengan tenaga kesehatan.',
      ],
    },
    {
      id: 'perubahan-dan-penghentian-layanan',
      heading: 'Perubahan dan penghentian layanan',
      paragraphs: [
        'Kami dapat menambah, mengubah, atau menghentikan sebagian fitur untuk perbaikan, keamanan, atau alasan operasional. Perubahan material akan diberitahukan melalui aplikasi atau email. Kamu dapat berhenti menggunakan layanan dan menghapus akun kapan saja melalui fitur Hapus akun.',
      ],
    },
    {
      id: 'hukum-yang-berlaku',
      heading: 'Hukum yang berlaku',
      paragraphs: [
        'Ketentuan ini diatur oleh hukum Republik Indonesia, termasuk UU PDP dan peraturan terkait lainnya. Sengketa akan diselesaikan secara musyawarah terlebih dahulu; bila tidak tercapai, diselesaikan melalui pengadilan yang berwenang di Indonesia.',
      ],
    },
    {
      id: 'kontak',
      heading: 'Kontak',
      paragraphs: [`Pertanyaan tentang Ketentuan Layanan dapat dikirim ke ${contact}.`],
    },
  ],
};

const disclaimerDocument: LegalDocument = {
  slug: 'disclaimer',
  appId: 'disclaimer',
  title: 'Disclaimer',
  metaTitle: 'Disclaimer — Kaloriku',
  metaDescription:
    'Batas penggunaan informasi gizi, perkiraan kalori, hasil AI, batas aman kalori, dan status data TKPI working copy di aplikasi Kaloriku.',
  intro:
    'Halaman ini menjelaskan batas penggunaan informasi gizi, perkiraan kalori, dan hasil AI di Kaloriku. Bacalah dengan saksama sebelum mengandalkan angka dari aplikasi untuk keputusan kesehatanmu.',
  updatedLabel,
  callout: {
    title: 'Data TKPI masih berstatus working copy',
    text: 'Katalog makanan bawaan pada tahap pengembangan ini memakai salinan kerja (working copy) TKPI Kementerian Kesehatan RI yang belum diverifikasi ulang secara menyeluruh dan belum memiliki izin distribusi komersial yang jelas. Data dapat berubah atau diganti sebelum rilis publik. Kaloriku tidak berafiliasi dengan, tidak disponsori oleh, dan tidak mendapat dukungan resmi dari Kemenkes RI.',
  },
  sections: [
    {
      id: 'bukan-nasihat-medis',
      heading: 'Bukan nasihat medis',
      paragraphs: [
        'Kaloriku adalah alat bantu pencatatan dan edukasi gizi, bukan penyedia layanan kesehatan. Isi aplikasi, termasuk target kalori, perkiraan makro, dan saran hasil AI, bukan merupakan nasihat medis, diagnosis, resep, atau rencana pengobatan. Kami bukan rumah sakit, klinik, dokter, atau ahli gizi berlisensi.',
      ],
    },
    {
      id: 'perkiraan-dapat-tidak-akurat',
      heading: 'Perkiraan dapat tidak akurat',
      bullets: [
        'Nilai kalori dan makro dihitung dari data yang kamu masukkan serta database komposisi pangan yang dapat memiliki variasi antar produk, merek, dan cara pengolahan.',
        'Estimasi foto AI menggunakan model pihak ketiga dan dapat keliru mengenali jenis makanan, bahan, atau ukuran porsi.',
        'Porsi rumah tangga (URT) seperti centong atau gelas adalah perkiraan yang dapat berbeda dari porsi aktual.',
        'Informasi barcode berasal dari Open Food Facts yang diisi kontributor publik sehingga dapat tidak lengkap atau tidak sesuai label kemasan.',
      ],
    },
    {
      id: 'konsultasi-tenaga-kesehatan',
      heading: 'Konsultasi tenaga kesehatan',
      paragraphs: [
        'Konsultasikan dengan dokter, ahli gizi, atau tenaga kesehatan berlisensi sebelum mengubah pola makan atau target berat badan, terutama jika kamu hamil atau menyusui, berusia di bawah 18 tahun, lansia, memiliki diabetes, penyakit jantung, gangguan ginjal, gangguan makan, sedang menjalani pengobatan, atau memiliki kondisi kesehatan khusus lainnya. Jangan menunda atau menghentikan pengobatan berdasarkan informasi dari aplikasi. Dalam keadaan darurat, segera hubungi layanan kesehatan terdekat.',
      ],
    },
    {
      id: 'batas-aman-kalori',
      heading: 'Batas aman kalori',
      paragraphs: [
        'Untuk membantu mencegah pembatasan kalori yang berbahaya, Kaloriku menerapkan batas bawah target harian sebesar 1.200 kkal untuk perempuan dan 1.500 kkal untuk laki-laki. Batas ini bersifat umum dan tidak disesuaikan dengan kondisi medis individu. Jangan mengonsumsi kalori di bawah batas tersebut tanpa pengawasan tenaga kesehatan. Jika kamu merasa lemas, pusing, atau mengalami gejala tidak sehat lainnya, hentikan pembatasan kalori dan cari bantuan medis.',
      ],
    },
    {
      id: 'data-tkpi-working-copy',
      heading: 'Data TKPI working copy',
      paragraphs: [
        'Katalog makanan bawaan pada tahap pengembangan ini memakai salinan kerja (working copy) Tabel Komposisi Pangan Indonesia (TKPI) Kementerian Kesehatan RI yang diperoleh dari sumber pihak ketiga. Data tersebut belum diverifikasi ulang secara menyeluruh, belum memiliki izin distribusi komersial yang jelas, dan dapat berubah atau diganti sebelum rilis publik. Kaloriku tidak berafiliasi dengan, tidak disponsori oleh, dan tidak mendapat dukungan resmi dari Kemenkes RI. Lihat halaman Lisensi & Atribusi untuk keterangan lebih lanjut.',
      ],
    },
    {
      id: 'tanggung-jawab-penggunaan',
      heading: 'Tanggung jawab penggunaan',
      paragraphs: [
        `Kamu menggunakan Kaloriku atas kemauan dan tanggung jawab sendiri. Kami tidak bertanggung jawab atas keputusan atau tindakan yang diambil berdasarkan informasi di aplikasi. Hubungi kami di ${contact} bila menemukan kesalahan data yang perlu diperbaiki.`,
      ],
    },
  ],
};

const licensesDocument: LegalDocument = {
  slug: 'lisensi',
  appId: 'licenses',
  title: 'Lisensi & Atribusi',
  metaTitle: 'Lisensi & Atribusi — Kaloriku',
  metaDescription:
    'Sumber dan status lisensi data gizi TKPI, estimasi porsi rumah tangga (URT), Open Food Facts (ODbL), font Space Grotesk dan Plus Jakarta Sans (SIL OFL 1.1), serta Flutter.',
  intro:
    'Kaloriku menggunakan data gizi, font, dan perangkat lunak pihak ketiga. Halaman ini mencantumkan sumber, status lisensi, dan atribusi yang wajib disebutkan. Catatan lengkap tersedia di berkas THIRD_PARTY_NOTICES.md pada repositori proyek.',
  updatedLabel,
  callout: {
    title: 'Status lisensi TKPI: belum jelas / belum dibersihkan',
    text: 'Data TKPI hanya digunakan sebagai working copy pengembangan internal dan belum untuk distribusi komersial sampai izin tertulis dari Kemenkes diperoleh atau dataset diganti dengan sumber yang berlisensi jelas. Kemenkes RI tidak memberikan dukungan atau afiliasi terhadap Kaloriku.',
  },
  sections: [
    {
      id: 'tkpi',
      heading: 'TKPI — Tabel Komposisi Pangan Indonesia (Kemenkes RI)',
      paragraphs: [
        'Katalog makanan bawaan (app/assets/catalog/foods_seed.json) dihasilkan dari salinan kerja data TKPI yang bersumber dari repositori publik dan situs panganku.org. Lisensi MIT pada repositori sumber hanya mencakup kode, bukan data komposisi pangan di dalamnya.',
      ],
      bullets: [
        'Status lisensi: belum jelas / belum dibersihkan untuk redistribusi komersial.',
        'Data hanya digunakan sebagai working copy pengembangan internal dan belum untuk distribusi komersial sampai izin tertulis dari Kemenkes diperoleh atau dataset diganti dengan sumber yang berlisensi jelas.',
        'Kemenkes RI tidak memberikan dukungan atau afiliasi terhadap Kaloriku.',
        'Tabel foods_global di Supabase remote belum diisi dengan data ini pada tahap pengembangan saat ini.',
      ],
    },
    {
      id: 'estimasi-porsi-rumah-tangga',
      heading: 'Estimasi porsi rumah tangga (URT)',
      paragraphs: [
        'Sebagian makanan memiliki tambahan satuan porsi rumah tangga (misalnya satu centong nasi = 100 g) dari berkas tools/catalog/urt_overrides.json. Nilai tersebut merupakan estimasi internal yang dibuat khusus untuk Kaloriku, bukan berasal dari Kemenkes, dan belum ditinjau oleh ahli gizi. Nilai dapat disesuaikan sebelum rilis.',
      ],
    },
    {
      id: 'open-food-facts',
      heading: 'Open Food Facts',
      paragraphs: [
        'Pencarian barcode memanfaatkan data produk dari Open Food Facts (openfoodfacts.org) yang tersedia di bawah Open Database License (ODbL). Atribusi diberikan kepada Open Food Facts dan kontributornya. Salinan data hasil pencarian dapat disimpan di tabel foods_global; kewajiban atribusi dan potensi kewajiban share-alike atas data turunan tersebut akan dievaluasi sebelum distribusi publik.',
      ],
    },
    {
      id: 'font',
      heading: 'Font',
      bullets: [
        'Space Grotesk — SIL Open Font License 1.1. Copyright 2020 The Space Grotesk Project Authors (https://github.com/floriankarsten/space-grotesk).',
        'Plus Jakarta Sans — SIL Open Font License 1.1.',
        'Teks lisensi OFL disertakan bersama berkas font dan tersedia di repositori proyek.',
      ],
    },
    {
      id: 'flutter-dart-dan-paket-open-source',
      heading: 'Flutter, Dart, dan paket open source',
      paragraphs: [
        'Aplikasi dibangun dengan Flutter dan Dart yang dirilis di bawah lisensi bergaya BSD. Atribusi lisensi Flutter tersedia melalui registri LICENSES yang dihasilkan Flutter. Paket open source lain yang digunakan tercantum dalam pubspec.lock beserta lisensinya masing-masing.',
      ],
    },
    {
      id: 'catatan-lengkap',
      heading: 'Catatan lengkap',
      paragraphs: [
        `Untuk provenance, commit sumber, checksum, dan status lisensi yang lebih rinci, lihat berkas THIRD_PARTY_NOTICES.md di repositori. Pertanyaan terkait lisensi dapat dikirim ke ${contact}.`,
      ],
    },
  ],
};

export const legalDocuments: Record<LegalSlug, LegalDocument> = {
  privasi: privacyDocument,
  ketentuan: termsDocument,
  disclaimer: disclaimerDocument,
  lisensi: licensesDocument,
};

export const legalDocumentList: readonly LegalDocument[] = [
  privacyDocument,
  termsDocument,
  disclaimerDocument,
  licensesDocument,
];
