export type Sex = 'male' | 'female';

export type ActivityLevel =
  | 'sedentary'
  | 'light'
  | 'moderate'
  | 'active'
  | 'very_active';

export type GoalType = 'lose' | 'maintain' | 'gain';

export interface NutritionInput {
  sex: Sex;
  age: number;
  heightCm: number;
  weightKg: number;
  activityLevel: ActivityLevel;
  goalType: GoalType;
  goalRateKgWeek?: number;
}

export interface NutritionResult {
  bmr: number;
  tdee: number;
  dailyDelta: number;
  rawTargetKcal: number;
  targetKcal: number;
  proteinG: number;
  carbG: number;
  fatG: number;
  fiberG: number;
  floorClamped: boolean;
  floorKcal: number;
}

export const NUTRITION_BOUNDS = {
  minAge: 13,
  maxAge: 100,
  minHeightCm: 100,
  maxHeightCm: 250,
  minWeightKg: 20,
  maxWeightKg: 400,
} as const;

export const FEMALE_FLOOR_KCAL = 1200;
export const MALE_FLOOR_KCAL = 1500;
export const RECOMMENDED_FIBER_G = 25;
const KCAL_PER_KG_FAT = 7700;
const PROTEIN_G_PER_KG = 1.6;
const FAT_SHARE = 0.25;

export const ACTIVITY_FACTORS: Record<ActivityLevel, number> = {
  sedentary: 1.2,
  light: 1.375,
  moderate: 1.55,
  active: 1.725,
  very_active: 1.9,
};

export interface ActivityOption {
  value: ActivityLevel;
  label: string;
  description: string;
  factor: number;
}

export const ACTIVITY_OPTIONS: readonly ActivityOption[] = [
  {
    value: 'sedentary',
    label: 'Jarang bergerak',
    description: 'Banyak duduk, hampir tanpa olahraga rutin',
    factor: 1.2,
  },
  {
    value: 'light',
    label: 'Aktivitas ringan',
    description: 'Jalan santai atau olahraga ringan 1–3 hari/minggu',
    factor: 1.375,
  },
  {
    value: 'moderate',
    label: 'Aktivitas sedang',
    description: 'Olahraga intensitas sedang 3–5 hari/minggu',
    factor: 1.55,
  },
  {
    value: 'active',
    label: 'Aktif berolahraga',
    description: 'Latihan rutin hampir setiap hari (6–7 hari/minggu)',
    factor: 1.725,
  },
  {
    value: 'very_active',
    label: 'Sangat aktif',
    description: 'Pekerjaan fisik berat atau latihan dua kali sehari',
    factor: 1.9,
  },
];

export const GOAL_OPTIONS: readonly { value: GoalType; label: string; hint: string }[] = [
  { value: 'lose', label: 'Turun berat', hint: 'Defisit kalori bertahap' },
  { value: 'maintain', label: 'Jaga berat', hint: 'Sesuai TDEE harian' },
  { value: 'gain', label: 'Naik berat', hint: 'Surplus kalori terkontrol' },
];

export const LOSE_RATES: readonly { value: number; label: string; delta: string }[] = [
  { value: 0.25, label: '0,25 kg/minggu', delta: 'Pelan · -275 kkal/hari' },
  { value: 0.5, label: '0,5 kg/minggu', delta: 'Disarankan · -550 kkal/hari' },
  { value: 0.75, label: '0,75 kg/minggu', delta: 'Agresif · -825 kkal/hari' },
];

export const GAIN_RATES: readonly { value: number; label: string; delta: string }[] = [
  { value: 0.25, label: '0,25 kg/minggu', delta: 'Pelan · +275 kkal/hari' },
  { value: 0.5, label: '0,5 kg/minggu', delta: 'Stabil · +550 kkal/hari' },
];

export const DEFAULT_NUTRITION_INPUT: NutritionInput = {
  sex: 'male',
  age: 28,
  heightCm: 170,
  weightKg: 70,
  activityLevel: 'moderate',
  goalType: 'lose',
  goalRateKgWeek: 0.5,
};

export function clampNum(val: number, min: number, max: number): number {
  if (!Number.isFinite(val)) return min;
  return Math.min(max, Math.max(min, val));
}

export function calculateNutrition(input: NutritionInput): NutritionResult {
  const age = Math.round(clampNum(input.age, NUTRITION_BOUNDS.minAge, NUTRITION_BOUNDS.maxAge));
  const heightCm = Math.round(
    clampNum(input.heightCm, NUTRITION_BOUNDS.minHeightCm, NUTRITION_BOUNDS.maxHeightCm),
  );
  const weightKg = clampNum(
    input.weightKg,
    NUTRITION_BOUNDS.minWeightKg,
    NUTRITION_BOUNDS.maxWeightKg,
  );

  const bmrBase = 10 * weightKg + 6.25 * heightCm - 5 * age;
  const bmr = input.sex === 'male' ? bmrBase + 5 : bmrBase - 161;
  const tdee = bmr * ACTIVITY_FACTORS[input.activityLevel];

  let rate = input.goalRateKgWeek ?? 0.5;
  if (input.goalType === 'lose') {
    rate = [0.25, 0.5, 0.75].includes(rate) ? rate : 0.5;
  } else if (input.goalType === 'gain') {
    rate = [0.25, 0.5].includes(rate) ? rate : 0.25;
  } else {
    rate = 0;
  }

  const dailyDelta =
    input.goalType === 'lose'
      ? (-rate * KCAL_PER_KG_FAT) / 7
      : input.goalType === 'gain'
        ? (rate * KCAL_PER_KG_FAT) / 7
        : 0;

  const rawTargetKcal = tdee + dailyDelta;
  const floorKcal = input.sex === 'male' ? MALE_FLOOR_KCAL : FEMALE_FLOOR_KCAL;
  const floorClamped = rawTargetKcal < floorKcal;
  const targetKcal = floorClamped ? floorKcal : Math.round(rawTargetKcal);

  const proteinG = Math.max(0, Math.round(PROTEIN_G_PER_KG * weightKg));
  const fatG = Math.max(0, Math.round((FAT_SHARE * targetKcal) / 9));
  const remainingKcal = targetKcal - 4 * proteinG - 9 * fatG;
  const carbG = remainingKcal <= 0 ? 0 : Math.round(remainingKcal / 4);

  return {
    bmr,
    tdee,
    dailyDelta,
    rawTargetKcal,
    targetKcal,
    proteinG,
    carbG,
    fatG,
    fiberG: RECOMMENDED_FIBER_G,
    floorClamped,
    floorKcal,
  };
}
