export type FoodCategory =
  | 'Makanan Pokok'
  | 'Lauk & Protein'
  | 'Hidangan Lengkap'
  | 'Sayur & Buah'
  | 'Jajanan & Minuman';

export const FOOD_CATEGORIES: readonly FoodCategory[] = [
  'Makanan Pokok',
  'Lauk & Protein',
  'Hidangan Lengkap',
  'Sayur & Buah',
  'Jajanan & Minuman',
];

export interface FoodServing {
  label: string;
  grams: number;
}

export interface SeoFoodItem {
  slug: string;
  name: string;
  aliases: readonly string[];
  category: FoodCategory;
  emoji: string;
  kcal100g: number;
  protein100g: number;
  carb100g: number;
  fat100g: number;
  fiber100g: number;
  servings: readonly FoodServing[];
  summary: string;
  dietTip: string;
  pairingSlugs: readonly string[];
}

export interface PortionNutrition {
  kcal: number;
  protein: number;
  carb: number;
  fat: number;
  fiber: number;
  pctDaily2000: number;
}

export const seoFoods: readonly SeoFoodItem[] = [
  // ---------------------------------------------------------------------------
  // Makanan Pokok (7)
  // ---------------------------------------------------------------------------
  {
    slug: 'nasi-putih',
    name: 'Nasi putih',
    aliases: ['nasi', 'beras putih', 'nasi pulen', 'nasi centong'],
    category: 'Makanan Pokok',
    emoji: '🍚',
    kcal100g: 130,
    protein100g: 2.4,
    carb100g: 28.6,
    fat100g: 0.2,
    fiber100g: 0.4,
    servings: [
      { label: 'centong', grams: 100 },
      { label: 'porsi sedang', grams: 150 },
      { label: 'piring penuh', grams: 200 },
    ],
    summary:
      'Sumber karbohidrat utama di meja makan Indonesia. Satu centong standar (100 g) menyumbang sekitar 130 kkal dan sangat mudah dipadukan dengan lauk berprotein tinggi.',
    dietTip:
      'Saat defisit kalori, cukup ukur porsi nasi 100–150 g dan penuhi sisa piring dengan sayur serta protein tanpa digoreng tebal agar lebih tahan kenyang.',
    pairingSlugs: ['ayam-goreng', 'telur-dadar', 'tempe-orek', 'sayur-bayam', 'nasi-merah'],
  },
  {
    slug: 'nasi-merah',
    name: 'Nasi merah',
    aliases: ['beras merah', 'nasi diet', 'brown rice'],
    category: 'Makanan Pokok',
    emoji: '🌾',
    kcal100g: 112,
    protein100g: 2.6,
    carb100g: 23.5,
    fat100g: 0.9,
    fiber100g: 1.8,
    servings: [
      { label: 'centong', grams: 100 },
      { label: 'porsi sedang', grams: 150 },
    ],
    summary:
      'Kalori per 100 g sedikit lebih rendah dibanding nasi putih dengan kandungan serat lebih tinggi sehingga pencernaan terasa lebih lambat dan stabil.',
    dietTip:
      'Jika belum terbiasa teksturnya, campurkan setengah porsi nasi merah dengan setengah nasi putih agar tetap nikmat dan konsisten jangka panjang.',
    pairingSlugs: ['nasi-putih', 'dada-ayam-panggang', 'telur-rebus', 'sayur-bayam'],
  },
  {
    slug: 'nasi-uduk',
    name: 'Nasi uduk',
    aliases: ['nasi santan', 'nasi uduk betawi'],
    category: 'Makanan Pokok',
    emoji: '🥥',
    kcal100g: 190,
    protein100g: 4.0,
    carb100g: 30.0,
    fat100g: 6.0,
    fiber100g: 0.5,
    servings: [
      { label: 'porsi', grams: 200 },
      { label: 'porsi kecil', grams: 150 },
    ],
    summary:
      'Dimasak dengan santan dan rempah sehingga kepadatan kalorinya lebih tinggi daripada nasi putih polos (sekitar 380 kkal per porsi 200 g, belum termasuk lauk).',
    dietTip:
      'Pilih lauk panggang atau telur rebus alih-alih semur berlemak tebal dan kerupuk berlebih agar total kalori sarapan tetap terjaga.',
    pairingSlugs: ['telur-dadar', 'tempe-orek', 'ayam-goreng', 'kerupuk'],
  },
  {
    slug: 'nasi-kuning',
    name: 'Nasi kuning',
    aliases: ['nasi kunyit', 'nasi tumpeng'],
    category: 'Makanan Pokok',
    emoji: '🟡',
    kcal100g: 175,
    protein100g: 3.8,
    carb100g: 30.0,
    fat100g: 4.0,
    fiber100g: 0.6,
    servings: [
      { label: 'porsi', grams: 200 },
      { label: 'porsi kecil', grams: 150 },
    ],
    summary:
      'Mirip nasi uduk dengan sentuhan kunyit dan santan ringan. Satu porsi nasi kuning saja sekitar 350 kkal sebelum tambahan orek tempe atau ayam suwir.',
    dietTip:
      'Catat lauk pelengkapnya secara terpisah di Kaloriku karena kombinasi perkedel, bihun, dan serundeng mudah menambah 200–300 kkal ekstra.',
    pairingSlugs: ['nasi-uduk', 'telur-dadar', 'tempe-orek', 'ayam-goreng'],
  },
  {
    slug: 'lontong',
    name: 'Lontong',
    aliases: ['lontong sayur', 'lontong beras'],
    category: 'Makanan Pokok',
    emoji: '🍙',
    kcal100g: 130,
    protein100g: 2.5,
    carb100g: 28.0,
    fat100g: 0.5,
    fiber100g: 0.4,
    servings: [
      { label: 'potong', grams: 100 },
      { label: 'batang utuh', grams: 180 },
    ],
    summary:
      'Karbohidrat padat berbasis beras dengan kadar air tinggi. Satu potong 100 g mengandung sekitar 130 kkal — hampir sama dengan satu centong nasi putih.',
    dietTip:
      'Pada hidangan sate atau gado-gado, kendalikan kalori dengan menghitung jumlah potong lontong dan takaran bumbu kacangnya.',
    pairingSlugs: ['ketupat', 'sate-ayam', 'gado-gado', 'soto-ayam'],
  },
  {
    slug: 'ketupat',
    name: 'Ketupat',
    aliases: ['kupat', 'ketupat sayur'],
    category: 'Makanan Pokok',
    emoji: '🟩',
    kcal100g: 130,
    protein100g: 2.5,
    carb100g: 28.0,
    fat100g: 0.5,
    fiber100g: 0.4,
    servings: [
      { label: 'buah', grams: 80 },
      { label: 'buah besar', grams: 150 },
    ],
    summary:
      'Tekstur padat dan praktis ditakar per buah. Satu buah ketupat berukuran sedang (80 g) menyumbang sekitar 104 kkal.',
    dietTip:
      'Ketupatnya sendiri rendah lemak; penentu kalori utama biasanya kuah santan atau bumbu kacang yang menyertainya.',
    pairingSlugs: ['lontong', 'rendang-sapi', 'soto-ayam', 'gado-gado'],
  },
  {
    slug: 'roti-tawar',
    name: 'Roti tawar',
    aliases: ['roti putih', 'roti gandum', 'sandwich'],
    category: 'Makanan Pokok',
    emoji: '🍞',
    kcal100g: 244,
    protein100g: 8.2,
    carb100g: 46.0,
    fat100g: 3.0,
    fiber100g: 2.6,
    servings: [
      { label: '2 lembar', grams: 50 },
      { label: 'lembar', grams: 25 },
    ],
    summary:
      'Pilihan sarapan kilat sebelum beraktivitas. Dua lembar roti tawar (50 g) berisi sekitar 122 kkal sebelum olesan selai, mentega, atau meses.',
    dietTip:
      'Padukan 2 lembar roti tawar dengan telur dadar atau telur rebus agar sarapan kaya protein dan tidak cepat lapar sebelum makan siang.',
    pairingSlugs: ['telur-dadar', 'telur-mata-sapi', 'kopi-susu', 'pisang-ambon'],
  },

  // ---------------------------------------------------------------------------
  // Lauk & Protein (12)
  // ---------------------------------------------------------------------------
  {
    slug: 'ayam-goreng',
    name: 'Ayam goreng',
    aliases: ['paha ayam goreng', 'dada ayam goreng', 'ayam kremes', 'ayam grg'],
    category: 'Lauk & Protein',
    emoji: '🍗',
    kcal100g: 254,
    protein100g: 24.7,
    carb100g: 2.9,
    fat100g: 15.8,
    fiber100g: 0,
    servings: [
      { label: 'potong sedang', grams: 85 },
      { label: 'potong besar', grams: 120 },
    ],
    summary:
      'Sumber protein favorit di Indonesia. Satu potong ayam goreng sedang (85 g) memasok sekitar 216 kkal dan 21 g protein, dengan tambahan lemak dari kulit serta minyak goreng.',
    dietTip:
      'Jika ingin memangkas ~60–80 kkal tanpa kehilangan protein, pilih bagian dada atau sisihkan kulit dan kremesan tepungnya.',
    pairingSlugs: ['ayam-bakar', 'dada-ayam-panggang', 'nasi-putih', 'tempe-goreng'],
  },
  {
    slug: 'ayam-bakar',
    name: 'Ayam bakar',
    aliases: ['ayam panggang kecap', 'ayam bakar madu', 'ayam bakar taliwang'],
    category: 'Lauk & Protein',
    emoji: '🍖',
    kcal100g: 195,
    protein100g: 25.0,
    carb100g: 6.5,
    fat100g: 7.5,
    fiber100g: 0,
    servings: [
      { label: 'potong sedang', grams: 100 },
      { label: 'potong kecil', grams: 80 },
    ],
    summary:
      'Opsi lauk ayam yang lebih ringan kalori daripada versi goreng tepung karena minyak lebih sedikit, walau olesan kecap manis tetap menambah sedikit karbohidrat.',
    dietTip:
      'Sandingkan dengan lalapan segar dan sambal terasi untuk volume makan besar dengan kalori terkendali.',
    pairingSlugs: ['ayam-goreng', 'dada-ayam-panggang', 'nasi-putih', 'tempe-goreng'],
  },
  {
    slug: 'dada-ayam-panggang',
    name: 'Dada ayam panggang',
    aliases: ['chicken breast', 'dada ayam rebus', 'dada fillet', 'dada ayam tanpa kulit'],
    category: 'Lauk & Protein',
    emoji: '🥩',
    kcal100g: 165,
    protein100g: 31.0,
    carb100g: 0,
    fat100g: 3.6,
    fiber100g: 0,
    servings: [
      { label: 'potong', grams: 100 },
      { label: 'porsi gym', grams: 150 },
    ],
    summary:
      'Juara rasio protein per kalori untuk target defisit atau bentuk massa otot: 100 g dada ayam matang tanpa kulit memberi sekitar 31 g protein hanya dalam 165 kkal.',
    dietTip:
      'Bumbui dengan bawang putih, ketumbar, lada, dan perasan jeruk nipis sebelum dipanggang di teflon atau air fryer agar tetap juicy.',
    pairingSlugs: ['nasi-merah', 'telur-rebus', 'sayur-sop', 'alpukat'],
  },
  {
    slug: 'telur-dadar',
    name: 'Telur dadar',
    aliases: ['telor dadar', 'dadar telur', 'omelet'],
    category: 'Lauk & Protein',
    emoji: '🍳',
    kcal100g: 156,
    protein100g: 11.6,
    carb100g: 1.4,
    fat100g: 11.4,
    fiber100g: 0,
    servings: [
      { label: 'butir', grams: 50 },
      { label: 'dadar warteg tebal', grams: 80 },
    ],
    summary:
      'Lauk praktis dan ekonomis dengan profil protein dan lemak seimbang. Satu porsi kecil 50 g (~1 butir) sekitar 78 kkal, sedangkan dadar tebal warteg bisa 125–150 kkal.',
    dietTip:
      'Tambahkan irisan daun bawang, tomat, atau bayam saat mengocok telur di rumah untuk menambah serat dan volume tanpa banyak kalori.',
    pairingSlugs: ['telur-rebus', 'telur-mata-sapi', 'nasi-putih', 'roti-tawar'],
  },
  {
    slug: 'telur-rebus',
    name: 'Telur rebus',
    aliases: ['telor rebus', 'telur ayam rebus', 'boiled egg'],
    category: 'Lauk & Protein',
    emoji: '🥚',
    kcal100g: 155,
    protein100g: 12.6,
    carb100g: 1.1,
    fat100g: 10.6,
    fiber100g: 0,
    servings: [
      { label: 'butir', grams: 50 },
      { label: '2 butir', grams: 100 },
    ],
    summary:
      'Cara olah telur paling presisi karena tidak menyerap minyak tambahan. Satu butir (50 g) berisi sekitar 78 kkal dengan ~6,3 g protein berkualitas tinggi.',
    dietTip:
      'Sangat bagus sebagai camilan sore atau pelengkap mie instan/soto agar rasa kenyang bertahan lebih lama.',
    pairingSlugs: ['telur-dadar', 'telur-mata-sapi', 'dada-ayam-panggang', 'nasi-merah'],
  },
  {
    slug: 'telur-mata-sapi',
    name: 'Telur mata sapi',
    aliases: ['telor ceplok', 'telur ceplok', 'sunny side up'],
    category: 'Lauk & Protein',
    emoji: '🍳',
    kcal100g: 185,
    protein100g: 12.8,
    carb100g: 1.5,
    fat100g: 14.0,
    fiber100g: 0,
    servings: [
      { label: 'butir', grams: 55 },
      { label: '2 butir', grams: 110 },
    ],
    summary:
      'Satu butir telur ceplok (55 g) umumnya sekitar 102 kkal tergantung jumlah minyak di wajan. Cocok di atas nasi goreng, mie, atau roti panggang.',
    dietTip:
      'Masak di wajan antilengket dengan semprotan tipis minyak untuk menjaga kalorinya mendekati telur rebus.',
    pairingSlugs: ['telur-rebus', 'nasi-goreng', 'mie-goreng', 'roti-tawar'],
  },
  {
    slug: 'tempe-goreng',
    name: 'Tempe goreng',
    aliases: ['tempe', 'tempe garit', 'fried tempeh'],
    category: 'Lauk & Protein',
    emoji: '🟫',
    kcal100g: 225,
    protein100g: 18.0,
    carb100g: 12.0,
    fat100g: 12.0,
    fiber100g: 3.5,
    servings: [
      { label: 'potong', grams: 40 },
      { label: '2 potong', grams: 80 },
    ],
    summary:
      'Protein nabati unggulan Indonesia yang juga kaya serat prebiotik. Satu potong tipis 40 g memasok sekitar 90 kkal dan 7,2 g protein.',
    dietTip:
      'Tempe menyerap minyak lebih banyak jika digoreng kering dalam minyak banyak; panggang atau air fry untuk menekan lemak berlebih.',
    pairingSlugs: ['tempe-orek', 'tempe-mendoan', 'tahu-goreng', 'nasi-putih'],
  },
  {
    slug: 'tempe-orek',
    name: 'Tempe orek',
    aliases: ['orek tempe', 'kering tempe', 'oseng tempe'],
    category: 'Lauk & Protein',
    emoji: '🧆',
    kcal100g: 192,
    protein100g: 12.3,
    carb100g: 14.3,
    fat100g: 9.7,
    fiber100g: 3.7,
    servings: [
      { label: 'porsi', grams: 60 },
      { label: 'sendok makan', grams: 25 },
    ],
    summary:
      'Menu wajib di warteg. Satu porsi lauk sekitar 60 g menghasilkan ±115 kkal dan tetap memberi ~7,4 g protein nabati beserta serat kedelai.',
    dietTip:
      'Versi orek basah dengan buncis atau cabai umumnya sedikit lebih rendah kalori per gram daripada kering tempe bergula banyak.',
    pairingSlugs: ['tempe-goreng', 'nasi-putih', 'sayur-bayam', 'telur-dadar'],
  },
  {
    slug: 'tempe-mendoan',
    name: 'Tempe mendoan',
    aliases: ['mendoan', 'tempe tepung', 'gorengan tempe'],
    category: 'Lauk & Protein',
    emoji: '🥟',
    kcal100g: 200,
    protein100g: 10.5,
    carb100g: 16.5,
    fat100g: 10.5,
    fiber100g: 2.2,
    servings: [
      { label: 'potong', grams: 45 },
      { label: '2 potong', grams: 90 },
    ],
    summary:
      'Balutan tepung dan goreng setengah matang membuat satu lembar mendoan (45 g) menyumbang sekitar 90 kkal — mudah naik cepat jika dimakan 3–4 buah sebagai camilan.',
    dietTip:
      'Jadikan mendoan bagian dari porsi lauk utama bersama nasi agar protein tempenya terhitung seimbang dan tidak kebablasan.',
    pairingSlugs: ['tempe-goreng', 'tahu-isi', 'pisang-goreng', 'es-teh-manis'],
  },
  {
    slug: 'tahu-goreng',
    name: 'Tahu goreng',
    aliases: ['tahu putih goreng', 'tahu kuning', 'tahu sumedang'],
    category: 'Lauk & Protein',
    emoji: '🟨',
    kcal100g: 115,
    protein100g: 9.7,
    carb100g: 2.5,
    fat100g: 7.5,
    fiber100g: 0.9,
    servings: [
      { label: 'potong', grams: 60 },
      { label: '2 potong', grams: 120 },
    ],
    summary:
      'Kadar air tinggi membuat tahu goreng polos lebih ringan kalori daripada lauk goreng bertepung: satu potong 60 g hanya sekitar 69 kkal.',
    dietTip:
      'Kombinasikan tahu dengan tempe atau telur saat makan siang supaya asupan protein harian tetap tinggi.',
    pairingSlugs: ['tahu-isi', 'tempe-goreng', 'pecel', 'sayur-sop'],
  },
  {
    slug: 'ikan-goreng',
    name: 'Ikan goreng',
    aliases: ['lele goreng', 'kembung goreng', 'nila goreng', 'ikan grg'],
    category: 'Lauk & Protein',
    emoji: '🐟',
    kcal100g: 230,
    protein100g: 22.0,
    carb100g: 4.0,
    fat100g: 14.0,
    fiber100g: 0,
    servings: [
      { label: 'potong / ekor sedang', grams: 80 },
      { label: 'ekor besar', grams: 120 },
    ],
    summary:
      'Ikan seperti kembung, lele, atau nila kaya protein dan asam lemak baik. Satu potong/ekor daging dapat dimakan (80 g) rata-rata sekitar 184 kkal.',
    dietTip:
      'Jika memungkinkan pilih ikan bakar atau pepes ikan untuk mempertahankan protein tinggi dengan kalori lemak goreng yang lebih minimal.',
    pairingSlugs: ['nasi-putih', 'sayur-bayam', 'tempe-goreng', 'ayam-bakar'],
  },
  {
    slug: 'rendang-sapi',
    name: 'Rendang sapi',
    aliases: ['rendang', 'rendang daging', 'nasi padang rendang'],
    category: 'Lauk & Protein',
    emoji: '🥘',
    kcal100g: 195,
    protein100g: 22.6,
    carb100g: 7.8,
    fat100g: 8.2,
    fiber100g: 1.5,
    servings: [
      { label: 'potong', grams: 60 },
      { label: 'potong besar', grams: 90 },
    ],
    summary:
      'Meskipun kaya bumbu santan yang meresap, daging sapinya sendiri padat protein (~13,5 g protein dan ±117 kkal untuk 1 potong standar 60 g).',
    dietTip:
      'Saat makan nasi Padang, nikmati 1 potong rendang dengan nasi 1 centong dan perbanyak daun singkong/timun serta batasi siraman kuah minyak.',
    pairingSlugs: ['nasi-putih', 'ketupat', 'ayam-goreng', 'telur-dadar'],
  },

  // ---------------------------------------------------------------------------
  // Hidangan Lengkap (9)
  // ---------------------------------------------------------------------------
  {
    slug: 'nasi-goreng',
    name: 'Nasi goreng',
    aliases: ['nasgor', 'nasi grg', 'nasi gorneg', 'nasi goreng tektek'],
    category: 'Hidangan Lengkap',
    emoji: '🍛',
    kcal100g: 168,
    protein100g: 4.2,
    carb100g: 24.0,
    fat100g: 6.0,
    fiber100g: 1.1,
    servings: [
      { label: 'porsi', grams: 250 },
      { label: 'porsi jumbo', grams: 350 },
    ],
    summary:
      'Satu porsi nasi goreng standar (250 g) umumnya berkisar 420 kkal sebelum tambahan telur ceplok, suwiran ayam ekstra, atau kerupuk.',
    dietTip:
      'Minta kurangi minyak saat pesan dan tambahkan ekstra telur rebus atau mentimun tomat agar lebih tinggi protein dan tidak terlalu berminyak.',
    pairingSlugs: ['telur-mata-sapi', 'kerupuk', 'es-teh-manis', 'mie-goreng'],
  },
  {
    slug: 'mie-goreng',
    name: 'Mie goreng',
    aliases: ['mi goreng', 'bakmi goreng', 'mie instan goreng', 'indomie goreng'],
    category: 'Hidangan Lengkap',
    emoji: '🍜',
    kcal100g: 190,
    protein100g: 5.0,
    carb100g: 27.0,
    fat100g: 7.0,
    fiber100g: 1.2,
    servings: [
      { label: 'porsi', grams: 250 },
      { label: 'bungkus instan matang', grams: 160 },
    ],
    summary:
      'Satu porsi mie goreng abang-abang (250 g) sekitar 475 kkal, sedangkan 1 bungkus mie goreng instan umumnya ~380–400 kkal. Tinggi karbohidrat, relatif rendah protein.',
    dietTip:
      'Lengkapi dengan sawi hijau dan 1–2 butir telur agar profil makronya jauh lebih seimbang daripada makan dua bungkus mie sekaligus.',
    pairingSlugs: ['telur-mata-sapi', 'telur-rebus', 'mie-ayam', 'nasi-goreng'],
  },
  {
    slug: 'bubur-ayam',
    name: 'Bubur ayam',
    aliases: ['bubur', 'burayam', 'bubur ayam jakarta'],
    category: 'Hidangan Lengkap',
    emoji: '🥣',
    kcal100g: 90,
    protein100g: 5.0,
    carb100g: 12.0,
    fat100g: 2.5,
    fiber100g: 0.6,
    servings: [
      { label: 'mangkuk / porsi', grams: 250 },
      { label: 'porsi besar', grams: 350 },
    ],
    summary:
      'Karena banyak mengandung air, bubur ayam terasa mengenyangkan di lambung dengan kalori dasar ~225 kkal per mangkuk (250 g).',
    dietTip:
      'Yang sering melonjakkan kalori bubur adalah cakwe, kerupuk, dan gorengan tambahan — takar topping-nya secara sadar atau tambah telur rebus untuk protein.',
    pairingSlugs: ['soto-ayam', 'telur-rebus', 'kerupuk', 'kopi-susu'],
  },
  {
    slug: 'soto-ayam',
    name: 'Soto ayam',
    aliases: ['soto lamongan', 'soto bening', 'soto kudus'],
    category: 'Hidangan Lengkap',
    emoji: '🍲',
    kcal100g: 60,
    protein100g: 5.0,
    carb100g: 3.0,
    fat100g: 3.0,
    fiber100g: 0.8,
    servings: [
      { label: 'mangkuk', grams: 300 },
      { label: 'mangkuk + koya/telur', grams: 350 },
    ],
    summary:
      'Soto ayam kuah bening termasuk menu makan yang sangat ramah kalori: semangkuk 300 g (belum termasuk nasi terpisah) rata-rata hanya sekitar 180 kkal.',
    dietTip:
      'Jika makan dengan nasi, batasi nasi 1 centong (100 g) dan fokus pada suwiran ayam serta tauge agar makan siang hangat tetap ringan.',
    pairingSlugs: ['nasi-putih', 'lontong', 'bubur-ayam', 'sayur-sop'],
  },
  {
    slug: 'bakso-sapi',
    name: 'Bakso sapi',
    aliases: ['mie bakso', 'bakso kuah', 'pentol bakso'],
    category: 'Hidangan Lengkap',
    emoji: '🍲',
    kcal100g: 135,
    protein100g: 8.5,
    carb100g: 12.0,
    fat100g: 5.8,
    fiber100g: 0.7,
    servings: [
      { label: 'porsi mangkuk', grams: 300 },
      { label: 'butir bakso', grams: 25 },
    ],
    summary:
      'Satu mangkuk bakso standar berisi 5–6 butir, mie/bihun, sawi, dan kuah kaldu (300 g) berkisar ~405 kkal dengan ~25 g protein.',
    dietTip:
      'Minta kuah bening, perbanyak sawi/tauge, kurangi mie kuning atau gorengan pangsit untuk memangkas 100–150 kkal dengan mudah.',
    pairingSlugs: ['mie-ayam', 'soto-ayam', 'es-teh-manis', 'tahu-isi'],
  },
  {
    slug: 'sate-ayam',
    name: 'Sate ayam',
    aliases: ['sate madura', 'sate daging ayam', 'sate'],
    category: 'Hidangan Lengkap',
    emoji: '🍢',
    kcal100g: 210,
    protein100g: 22.0,
    carb100g: 8.0,
    fat100g: 10.0,
    fiber100g: 1.0,
    servings: [
      { label: '5 tusuk', grams: 125 },
      { label: '10 tusuk (1 porsi)', grams: 250 },
      { label: '1 tusuk', grams: 25 },
    ],
    summary:
      'Tinggi protein! Lima tusuk sate ayam (±125 g) memberi ~263 kkal dan 27,5 g protein, sedangkan 10 tusuk dengan bumbu kacang kental bisa mencapai 525+ kkal.',
    dietTip:
      'Minta bumbu kacang ditaruh terpisah atau pilih kecap cabai bawang bila sedang menjaga asupan kalori tetap ketat.',
    pairingSlugs: ['lontong', 'ayam-bakar', 'soto-ayam', 'es-teh-manis'],
  },
  {
    slug: 'mie-ayam',
    name: 'Mie ayam',
    aliases: ['mi ayam', 'yamien', 'mie ayam pangsit'],
    category: 'Hidangan Lengkap',
    emoji: '🍜',
    kcal100g: 155,
    protein100g: 6.8,
    carb100g: 21.0,
    fat100g: 4.8,
    fiber100g: 1.2,
    servings: [
      { label: 'mangkuk', grams: 300 },
      { label: 'porsi + pangsit', grams: 350 },
    ],
    summary:
      'Semangkuk mie ayam standar (300 g) menyumbang sekitar 465 kkal — mayoritas dari mie telur dan minyak bumbu di dasar mangkuk.',
    dietTip:
      'Pesan porsi setengah mie dengan ekstra sawi atau tambah 2 butir bakso/telur rebus agar lebih mengenyangkan tanpa kelebihan karbohidrat.',
    pairingSlugs: ['bakso-sapi', 'mie-goreng', 'es-teh-manis', 'soto-ayam'],
  },
  {
    slug: 'gado-gado',
    name: 'Gado-gado',
    aliases: ['lotek', 'gado gado', 'salad bumbu kacang'],
    category: 'Hidangan Lengkap',
    emoji: '🥗',
    kcal100g: 145,
    protein100g: 6.2,
    carb100g: 13.5,
    fat100g: 7.5,
    fiber100g: 3.1,
    servings: [
      { label: 'porsi', grams: 250 },
      { label: 'porsi + lontong', grams: 320 },
    ],
    summary:
      'Penuh serat dari aneka sayuran rebus plus protein dari tahu, tempe, dan telur. Satu porsi sedang (250 g) berkisar ~363 kkal.',
    dietTip:
      'Minta bumbu kacang dituang secukupnya atau disisihkan sebagian karena saus kacang menyumbang porsi lemak dan kalori terbesar.',
    pairingSlugs: ['pecel', 'lontong', 'tahu-goreng', 'tempe-goreng'],
  },
  {
    slug: 'pecel',
    name: 'Pecel',
    aliases: ['nasi pecel', 'pecel sayur', 'pecel madiun'],
    category: 'Hidangan Lengkap',
    emoji: '🥬',
    kcal100g: 120,
    protein100g: 4.5,
    carb100g: 12.0,
    fat100g: 6.0,
    fiber100g: 3.4,
    servings: [
      { label: 'porsi sayur + bumbu', grams: 200 },
      { label: 'porsi lengkap nasi', grams: 320 },
    ],
    summary:
      'Pecel sayur tanpa nasi (200 g) hanya sekitar 240 kkal dan menyumbang hampir 7 g serat harian. Sangat segar untuk makan siang.',
    dietTip:
      'Padukan pecel dengan telur dadar, tempe bacem, atau dada ayam panggang, lalu nikmati rempeyek secukupnya saja.',
    pairingSlugs: ['gado-gado', 'nasi-putih', 'tempe-goreng', 'telur-rebus'],
  },

  // ---------------------------------------------------------------------------
  // Sayur & Buah (6)
  // ---------------------------------------------------------------------------
  {
    slug: 'sayur-bayam',
    name: 'Sayur bayam',
    aliases: ['sayur bening bayam', 'bayam bening', 'spinach'],
    category: 'Sayur & Buah',
    emoji: '🥬',
    kcal100g: 36,
    protein100g: 2.9,
    carb100g: 4.9,
    fat100g: 0.5,
    fiber100g: 2.8,
    servings: [
      { label: 'mangkuk', grams: 100 },
      { label: 'mangkuk besar', grams: 150 },
    ],
    summary:
      'Lauk pendamping berkalori sangat rendah: 1 mangkuk sayur bening bayam (100 g) hanya ±36 kkal namun kaya serat, folat, dan zat besi.',
    dietTip:
      'Tambahkan semangkuk sayur bening ke tiap waktu makan untuk memperbesar volume makanan tanpa menggeser anggaran kalori.',
    pairingSlugs: ['sayur-sop', 'nasi-putih', 'tempe-orek', 'ikan-goreng'],
  },
  {
    slug: 'sayur-sop',
    name: 'Sayur sop',
    aliases: ['sop sayur', 'sup wortel kentang', 'sayur bening'],
    category: 'Sayur & Buah',
    emoji: '🥣',
    kcal100g: 42,
    protein100g: 1.8,
    carb100g: 6.5,
    fat100g: 1.0,
    fiber100g: 2.1,
    servings: [
      { label: 'mangkuk', grams: 200 },
      { label: 'mangkuk besar', grams: 250 },
    ],
    summary:
      'Kuah bening berisi wortel, kol, buncis, dan sedikit kentang menghasilkan hanya ~84 kkal per mangkuk (200 g).',
    dietTip:
      'Bisa ditambah suwiran dada ayam atau tahu putih agar langsung menjadi hidangan satu mangkuk yang tinggi protein.',
    pairingSlugs: ['sayur-bayam', 'dada-ayam-panggang', 'tahu-goreng', 'soto-ayam'],
  },
  {
    slug: 'pisang-ambon',
    name: 'Pisang ambon',
    aliases: ['pisang', 'banana', 'pisang cavendish', 'buah pisang'],
    category: 'Sayur & Buah',
    emoji: '🍌',
    kcal100g: 99,
    protein100g: 1.2,
    carb100g: 24.3,
    fat100g: 0.2,
    fiber100g: 2.6,
    servings: [
      { label: 'buah sedang', grams: 100 },
      { label: 'buah kecil', grams: 75 },
    ],
    summary:
      'Camilan praktis sebelum olahraga maupun pengganjal lapar sore. Satu buah pisang ambon (100 g daging buah) sekitar 99 kkal dan 2,6 g serat.',
    dietTip:
      'Cocok dimakan segar daripada diolah menjadi pisang goreng berlapis tepung dan gula.',
    pairingSlugs: ['pisang-goreng', 'apel', 'pepaya', 'roti-tawar'],
  },
  {
    slug: 'alpukat',
    name: 'Alpukat',
    aliases: ['buah alpukat', 'jus alpukat', 'avocado'],
    category: 'Sayur & Buah',
    emoji: '🥑',
    kcal100g: 160,
    protein100g: 2.0,
    carb100g: 8.5,
    fat100g: 14.7,
    fiber100g: 6.7,
    servings: [
      { label: 'setengah buah (daging)', grams: 100 },
      { label: '1 buah utuh', grams: 180 },
    ],
    summary:
      'Kaya lemak tak jenuh tunggal dan serat tinggi (6,7 g per 100 g) yang sangat membantu menjaga rasa kenyang lebih awet.',
    dietTip:
      'Nikmati alpukat potong atau diblender dengan air/susu rendah lemak tanpa tambahan susu kental manis atau sirup cokelat berlebih.',
    pairingSlugs: ['dada-ayam-panggang', 'telur-rebus', 'pisang-ambon', 'apel'],
  },
  {
    slug: 'apel',
    name: 'Apel',
    aliases: ['apel merah', 'apel malang', 'apel fuji'],
    category: 'Sayur & Buah',
    emoji: '🍎',
    kcal100g: 52,
    protein100g: 0.3,
    carb100g: 13.8,
    fat100g: 0.2,
    fiber100g: 2.4,
    servings: [
      { label: 'buah sedang', grams: 150 },
      { label: 'buah kecil', grams: 110 },
    ],
    summary:
      'Buah segar renyah yang sangat hemat kalori: satu buah apel sedang (150 g) hanya sekitar 78 kkal dengan 3,6 g serat pektin.',
    dietTip:
      'Cuci bersih dan makan beserta kulitnya supaya serat dan rasa kenyang maksimal.',
    pairingSlugs: ['pepaya', 'pisang-ambon', 'alpukat', 'sayur-bayam'],
  },
  {
    slug: 'pepaya',
    name: 'Pepaya',
    aliases: ['buah pepaya', 'pepaya california', 'papaya'],
    category: 'Sayur & Buah',
    emoji: '🧡',
    kcal100g: 43,
    protein100g: 0.5,
    carb100g: 10.8,
    fat100g: 0.3,
    fiber100g: 1.7,
    servings: [
      { label: 'potong sedang', grams: 150 },
      { label: 'mangkuk potong', grams: 200 },
    ],
    summary:
      'Salah satu buah paling hemat kalori dan ramah pencernaan: satu potong besar 150 g hanya menyumbang ±65 kkal dengan rasa manis alami.',
    dietTip:
      'Pengganti camilan manis terbaik setelah makan malam ketika masih ingin sesuatu yang segar.',
    pairingSlugs: ['apel', 'pisang-ambon', 'alpukat', 'sayur-sop'],
  },

  // ---------------------------------------------------------------------------
  // Jajanan & Minuman (6)
  // ---------------------------------------------------------------------------
  {
    slug: 'kopi-susu',
    name: 'Kopi susu',
    aliases: ['es kopi susu', 'kopi susu gula aren', 'latte', 'kopsu'],
    category: 'Jajanan & Minuman',
    emoji: '☕',
    kcal100g: 45,
    protein100g: 1.05,
    carb100g: 5.7,
    fat100g: 1.9,
    fiber100g: 0,
    servings: [
      { label: 'gelas kecil (200 ml)', grams: 200 },
      { label: 'cup kafe (300 ml)', grams: 300 },
    ],
    summary:
      'Kalori kopi susu sangat bergantung pada susu full cream dan gula arennya. Segelas kecil kurang gula ±90 kkal, sementara ukuran kafe manis reguler bisa 140–220 kkal.',
    dietTip:
      'Pilih opsi "less sugar" atau susu rendah lemak bila kamu minum kopi setiap pagi agar tidak diam-diam menghabiskan 150+ kkal cairan.',
    pairingSlugs: ['es-teh-manis', 'roti-tawar', 'pisang-goreng', 'martabak-telur'],
  },
  {
    slug: 'es-teh-manis',
    name: 'Es teh manis',
    aliases: ['teh manis', 'teh tawar', 'es teh'],
    category: 'Jajanan & Minuman',
    emoji: '🧋',
    kcal100g: 59,
    protein100g: 0,
    carb100g: 14.8,
    fat100g: 0,
    fiber100g: 0,
    servings: [
      { label: 'gelas (200 ml)', grams: 200 },
      { label: 'gelas jumbo (350 ml)', grams: 350 },
    ],
    summary:
      'Minuman penyerta paling populer saat makan siang. Segelas es teh manis standar (~2 sdm gula) sekitar 118 kkal, padahal tidak memberi rasa kenyang.',
    dietTip:
      'Mengganti es teh manis 2 kali sehari menjadi es teh tawar atau air putih menghemat >230 kkal/hari — hampir setara defisit 1 kg dalam sebulan!',
    pairingSlugs: ['kopi-susu', 'nasi-goreng', 'bakso-sapi', 'ayam-goreng'],
  },
  {
    slug: 'pisang-goreng',
    name: 'Pisang goreng',
    aliases: ['pisgor', 'gorengan pisang', 'pisang pasir'],
    category: 'Jajanan & Minuman',
    emoji: '🍌',
    kcal100g: 220,
    protein100g: 2.0,
    carb100g: 35.0,
    fat100g: 8.0,
    fiber100g: 1.5,
    servings: [
      { label: 'buah (sedang)', grams: 60 },
      { label: 'buah kecil', grams: 40 },
    ],
    summary:
      'Berbeda jauh dari pisang segar (99 kkal/100 g), adonan tepung dan minyak goreng melipatgandakan kalorinya menjadi ±132 kkal per buah ukuran sedang (60 g).',
    dietTip:
      'Jika sedang ingin ngemil gorengan sore, batasi cukup 1 potong dan imbangi dengan kopi hitam atau teh tawar tanpa gula.',
    pairingSlugs: ['pisang-ambon', 'tempe-mendoan', 'tahu-isi', 'kopi-susu'],
  },
  {
    slug: 'tahu-isi',
    name: 'Tahu isi',
    aliases: ['tahu berontak', 'tahu susur', 'gorengan tahu'],
    category: 'Jajanan & Minuman',
    emoji: '🥟',
    kcal100g: 180,
    protein100g: 8.0,
    carb100g: 15.0,
    fat100g: 10.0,
    fiber100g: 1.6,
    servings: [
      { label: 'buah', grams: 60 },
      { label: 'buah kecil', grams: 40 },
    ],
    summary:
      'Tahu putih berisi sayur tumis lalu dibalut tepung goreng ini menyumbang ~108 kkal untuk ukuran sedang (60 g), dan sekitar ~72 kkal untuk ukuran kecil (40 g).',
    dietTip:
      'Perhatikan jumlah gorengan saat rapat atau nongkrong: 3 buah gorengan campur sudah setara 300–360 kkal (hampir satu piring nasi + lauk).',
    pairingSlugs: ['tahu-goreng', 'tempe-mendoan', 'pisang-goreng', 'es-teh-manis'],
  },
  {
    slug: 'martabak-telur',
    name: 'Martabak telur',
    aliases: ['martabak asin', 'martabak bebek', 'martabak'],
    category: 'Jajanan & Minuman',
    emoji: '🫓',
    kcal100g: 250,
    protein100g: 12.0,
    carb100g: 20.0,
    fat100g: 14.0,
    fiber100g: 1.2,
    servings: [
      { label: 'potong', grams: 80 },
      { label: '2 potong', grams: 160 },
    ],
    summary:
      'Jajanan malam favorit dengan kulit renyah berlemak dan isian telur serta daging cincang. Satu potong sedang (80 g) rata-rata sekitar 200 kkal.',
    dietTip:
      'Nikmati bersama acar mentimun dan cabai rawit dalam 1–2 potong sebagai bagian porsi makan malam, bukan habis setengah kotak sendirian.',
    pairingSlugs: ['telur-dadar', 'tempe-mendoan', 'kopi-susu', 'es-teh-manis'],
  },
  {
    slug: 'kerupuk',
    name: 'Kerupuk',
    aliases: ['kerupuk putih', 'kerupuk udang', 'kerupuk blek', 'krupuk'],
    category: 'Jajanan & Minuman',
    emoji: '🍘',
    kcal100g: 480,
    protein100g: 6.0,
    carb100g: 58.0,
    fat100g: 24.0,
    fiber100g: 0.5,
    servings: [
      { label: 'keping putih (blek)', grams: 15 },
      { label: 'keping kecil', grams: 10 },
    ],
    summary:
      'Terlihat ringan dan renyah, tetapi kerupuk padat energi (~480 kkal per 100 g). Satu keping kerupuk putih ukuran warung (15 g) sudah berisi sekitar 72 kkal.',
    dietTip:
      'Jika sedang ketat mengejar target harian, makan 1 keping saja sebagai aksen kriuk — 3–4 keping kerupuk putih setara kalori 2 centong nasi.',
    pairingSlugs: ['nasi-goreng', 'bubur-ayam', 'nasi-uduk', 'soto-ayam'],
  },
];

export function getFoodBySlug(slug: string): SeoFoodItem | undefined {
  return seoFoods.find((item) => item.slug === slug);
}

export function getRelatedFoods(food: SeoFoodItem, limit = 4): SeoFoodItem[] {
  const bySlug = new Map(seoFoods.map((item) => [item.slug, item]));
  const picked: SeoFoodItem[] = [];
  for (const slug of food.pairingSlugs) {
    const match = bySlug.get(slug);
    if (match && match.slug !== food.slug) {
      picked.push(match);
    }
    if (picked.length >= limit) return picked;
  }
  for (const candidate of seoFoods) {
    if (
      candidate.slug !== food.slug &&
      candidate.category === food.category &&
      !picked.some((p) => p.slug === candidate.slug)
    ) {
      picked.push(candidate);
    }
    if (picked.length >= limit) return picked;
  }
  return picked;
}

export function calcPortionNutrition(food: SeoFoodItem, grams: number): PortionNutrition {
  const safeGrams = Number.isFinite(grams) && grams > 0 ? grams : 0;
  const factor = safeGrams / 100;
  const kcal = Math.round(food.kcal100g * factor);
  const protein = Math.round(food.protein100g * factor * 10) / 10;
  const carb = Math.round(food.carb100g * factor * 10) / 10;
  const fat = Math.round(food.fat100g * factor * 10) / 10;
  const fiber = Math.round(food.fiber100g * factor * 10) / 10;
  const pctDaily2000 = Math.round((kcal / 2000) * 100);
  return { kcal, protein, carb, fat, fiber, pctDaily2000 };
}

export function formatIdNumber(val: number, maxDecimals = 1): string {
  return val.toLocaleString('id-ID', {
    minimumFractionDigits: 0,
    maximumFractionDigits: maxDecimals,
  });
}
