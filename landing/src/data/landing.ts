export interface StatItem {
  value: string;
  label: string;
}

export interface CatalogExample {
  slug: string;
  name: string;
  portion: string;
  kcal: string;
}

export interface DemoFood {
  id: string;
  emoji: string;
  name: string;
  portion: string;
  kcal: number;
  protein: number;
  carb: number;
  fat: number;
  fiber: number;
}

export interface DemoPreset {
  id: string;
  label: string;
  foodIds: readonly string[];
  glasses: number;
}

export interface ShowcaseScreen {
  id: 'riwayat' | 'berat' | 'onboarding';
  tabLabel: string;
  eyebrow: string;
  title: string;
  description: string;
  bullets: readonly string[];
  image: string;
  alt: string;
}

export interface StepItem {
  num: string;
  title: string;
  description: string;
  highlightNote?: string;
}

export interface FaqItem {
  question: string;
  answer: readonly string[];
  link?: { label: string; href: string };
}

export const stats: readonly StatItem[] = [
  { value: '1.168', label: 'Pangan Indonesia (katalog TKPI)*' },
  { value: '5', label: 'Cara catat: cari, foto AI, scan, cepat, paket' },
  { value: '100%', label: 'Tetap jalan lokal saat tanpa internet' },
  { value: 'Rp0', label: 'Fitur inti, tanpa biaya langganan' },
];

export const marqueeItems: readonly string[] = [
  '1.168 pangan Indonesia (TKPI)',
  'Pencarian pintar sinonim & typo',
  'Foto AI + koreksi porsi',
  'Scan barcode Open Food Facts',
  'Air minum interaktif per gelas',
  'Pelacakan serat harian',
  'Paket makan 1-tap',
  'Resep multi-bahan',
  'Target berat & proyeksi',
  'Kalender kepatuhan 7 & 30 hari',
  'Offline-first + sinkron otomatis',
];

export const catalogExamples: readonly CatalogExample[] = [
  { slug: 'nasi-putih', name: 'Nasi putih', portion: '1 centong (100 g)', kcal: '130 kkal' },
  { slug: 'kopi-susu', name: 'Kopi susu', portion: '1 gelas (200 ml)', kcal: '90 kkal' },
  { slug: 'roti-tawar', name: 'Roti tawar', portion: '2 lembar (50 g)', kcal: '122 kkal' },
  { slug: 'telur-dadar', name: 'Telur dadar', portion: '1 butir (50 g)', kcal: '78 kkal' },
];

export const demoFoods: readonly DemoFood[] = [
  {
    id: 'nasi',
    emoji: '🍚',
    name: 'Nasi putih',
    portion: '1 centong · 100 g',
    kcal: 130,
    protein: 2.4,
    carb: 28.6,
    fat: 0.2,
    fiber: 0.4,
  },
  {
    id: 'ayam',
    emoji: '🍗',
    name: 'Ayam goreng',
    portion: '1 potong · 85 g',
    kcal: 216,
    protein: 21.0,
    carb: 2.5,
    fat: 13.4,
    fiber: 0,
  },
  {
    id: 'telur',
    emoji: '🥚',
    name: 'Telur dadar',
    portion: '1 butir · 50 g',
    kcal: 78,
    protein: 5.8,
    carb: 0.7,
    fat: 5.7,
    fiber: 0,
  },
  {
    id: 'tempe',
    emoji: '🧆',
    name: 'Tempe orek',
    portion: '1 porsi · 60 g',
    kcal: 115,
    protein: 7.4,
    carb: 8.6,
    fat: 5.8,
    fiber: 2.2,
  },
  {
    id: 'bayam',
    emoji: '🥬',
    name: 'Sayur bayam',
    portion: '1 mangkok · 100 g',
    kcal: 36,
    protein: 2.9,
    carb: 4.9,
    fat: 0.5,
    fiber: 2.8,
  },
  {
    id: 'kopi',
    emoji: '☕',
    name: 'Kopi susu',
    portion: '1 gelas · 200 ml',
    kcal: 90,
    protein: 2.1,
    carb: 11.4,
    fat: 3.8,
    fiber: 0,
  },
  {
    id: 'roti',
    emoji: '🍞',
    name: 'Roti tawar',
    portion: '2 lembar · 50 g',
    kcal: 122,
    protein: 4.1,
    carb: 23.0,
    fat: 1.5,
    fiber: 1.3,
  },
  {
    id: 'pisang',
    emoji: '🍌',
    name: 'Pisang ambon',
    portion: '1 buah · 100 g',
    kcal: 99,
    protein: 1.2,
    carb: 24.3,
    fat: 0.2,
    fiber: 2.6,
  },
];

export const demoPresets: readonly DemoPreset[] = [
  {
    id: 'sarapan',
    label: 'Contoh Sarapan',
    foodIds: ['roti', 'telur', 'kopi'],
    glasses: 2,
  },
  {
    id: 'warteg',
    label: 'Makan Siang Warteg',
    foodIds: ['nasi', 'ayam', 'tempe', 'bayam'],
    glasses: 5,
  },
  {
    id: 'reset',
    label: 'Kosongkan',
    foodIds: [],
    glasses: 0,
  },
];

export const showcaseScreens: readonly ShowcaseScreen[] = [
  {
    id: 'riwayat',
    tabLabel: 'Riwayat & Kepatuhan',
    eyebrow: 'Riwayat 7 & 30 hari',
    title: 'Kalender kepatuhan & penyumbang kalori terbesar.',
    description:
      'Pantau rata-rata kalori dan makro, lihat hari mana yang sesuai target lewat heatmap kalender, dan temukan 5 makanan penyumbang kalori atau protein terbesar.',
    bullets: [
      'Grafik batang 7 & 30 hari lengkap dengan garis target',
      'Heatmap kalender interaktif — ketuk hari untuk lihat ringkasan',
      'Daftar Top 5 penyumbang kalori & protein harian',
      'Ekspor JSON/CSV kapan saja dari halaman Akun',
    ],
    image: '/screenshots/riwayat.webp',
    alt: 'Layar Riwayat Kaloriku bergaya Neo-Brutalist: rata-rata 1.913 kkal, grafik batang 7 hari (11 Des - 17 Des) dengan garis target 2.100 kkal, dan rata-rata makro.',
  },
  {
    id: 'berat',
    tabLabel: 'Target & Tren Berat',
    eyebrow: 'Berat badan & proyeksi',
    title: 'Grafik berat interaktif dengan rata-rata bergerak 7 hari.',
    description:
      'Geser titik grafik untuk melihat detail harian, pasang target berat badan, dan dapatkan perkiraan kapan target tercapai berdasarkan tren aslimu.',
    bullets: [
      'Touch scrubbing langsung di garis berat harian & rata-rata 7 hari',
      'Garis target berat + kartu progres & estimasi minggu tercapai',
      'Catat aktivitas (MET) untuk perkiraan kalori keluar & defisit',
      'Kartu bagikan ringkasan harian siap simpan',
    ],
    image: '/screenshots/berat.webp',
    alt: 'Layar Berat badan Kaloriku: berat terakhir 60,5 kg (turun 1,3 kg dalam 30 hari), grafik tren dengan garis target 58,0 kg, dan proyeksi tercapai sekitar 8 minggu.',
  },
  {
    id: 'onboarding',
    tabLabel: 'Pengaturan Target',
    eyebrow: 'Profil & target aman',
    title: 'Target harian dihitung otomatis dalam 6 langkah singkat.',
    description:
      'Cukup isi data dasar dan tujuanmu (turun, jaga, atau naik berat). Kaloriku menghitung target kalori dan makro dengan batas aman harian.',
    bullets: [
      'Batas aman minimum 1.200 kkal (perempuan) & 1.500 kkal (laki-laki)',
      'Pembagian otomatis target Protein, Karbo, dan Lemak',
      'Mode Terang & Gelap bisa diganti kapan saja di Akun',
      'Tersedia di HP maupun sidebar desktop (>= 900 px)',
    ],
    image: '/screenshots/onboarding.webp',
    alt: 'Layar pengaturan profil Kaloriku: Langkah 1 dari 6, Tentang kamu, kartu pilihan Laki-laki terpilih dan Perempuan dengan tombol Lanjut bergaya Neo-Brutalist.',
  },
];

export const howItWorksSteps: readonly StepItem[] = [
  {
    num: '01',
    title: 'Atur target harianmu',
    description:
      'Isi profil singkat — jenis kelamin, tanggal lahir, tinggi, berat, dan aktivitas. Kaloriku menghitung kebutuhan kalorimu dan menerapkan batas aman 1.200 kkal untuk perempuan serta 1.500 kkal untuk laki-laki.',
  },
  {
    num: '02',
    title: 'Catat makanan, air, & aktivitas',
    description:
      'Cari cepat dengan sinonim/typo di katalog 1.168 pangan, buat resep multi-bahan, scan barcode, foto piring dengan AI, atau pakai Paket Makan 1-tap. Catat juga air minum per gelas dan olahraga.',
  },
  {
    num: '03',
    title: 'Pantau progres & konsistensi',
    description:
      'Lihat sisa kalori, makro, dan serat hari ini. Buka heatmap kepatuhan 7 atau 30 hari, geser grafik berat badan untuk melihat proyeksi target, dan bagikan ringkasanmu.',
  },
];

export const faqs: readonly FaqItem[] = [
  {
    question: 'Seberapa akurat estimasi foto AI?',
    answer: [
      'Estimasi foto dibuat oleh model AI pihak ketiga (Google Gemini) dan bisa keliru mengenali jenis makanan, bahan, atau ukuran porsi. Karena itu hasilnya selalu bisa dikoreksi: ganti item, sesuaikan porsi, atau hapus sebelum disimpan. Untuk angka yang lebih pasti, gunakan katalog pangan atau barcode.',
    ],
  },
  {
    question: 'Apakah Kaloriku gratis?',
    answer: [
      'Fitur inti Kaloriku gratis: mencatat makanan, resep multi-bahan, paket makan, air minum, serat, aktivitas, katalog pangan, riwayat, berat badan, dan ekspor data. Fitur AI foto dan barcode memakai kuota harian untuk mencegah penyalahgunaan.',
    ],
  },
  {
    question: 'Apa yang terjadi dengan data saya?',
    answer: [
      'Data disimpan di perangkat agar tetap bisa dibuka tanpa internet, lalu disinkronkan ke akunmu saat tersambung lagi. Kamu bisa mengekspor data JSON/CSV atau menghapus akun kapan saja dari aplikasi. Foto makanan AI tidak disimpan di server, database, maupun log Kaloriku.',
    ],
    link: { label: 'Baca Kebijakan Privasi', href: '/privasi' },
  },
  {
    question: 'Bisa dipasang seperti aplikasi di HP?',
    answer: [
      'Bisa. Kaloriku bisa dipasang seperti aplikasi biasa langsung dari browser — tanpa perlu unduh dari Play Store atau App Store. Buka dulu lewat tombol "Buka aplikasi", lalu ikuti langkah pemasangan sesuai perangkatmu. Setelah terpasang, Kaloriku punya ikon sendiri di layar utama dan tetap bisa dipakai tanpa internet.',
    ],
    link: { label: 'Lihat cara memasang aplikasi', href: '#pasang' },
  },
];
