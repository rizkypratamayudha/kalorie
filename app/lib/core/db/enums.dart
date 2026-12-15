/// Closed value sets shared with the Supabase schema (`tech-stack.md` §6.1).
///
/// The Postgres tables store these as `text` guarded by `CHECK` constraints.
/// Locally they're `TEXT` columns using drift's `textEnum`, which stores the
/// **enum value name** verbatim. That means the Dart enum names have to match
/// the SQL values byte for byte, e.g. `very_active` (not `veryActive`).
library;

/// `profiles.sex`.
enum Sex { male, female }

/// `profiles.activity_level`.
enum ActivityLevel {
  sedentary,
  light,
  moderate,
  active,

  // Matches the `activity_level` check constraint in Postgres.
  // ignore: constant_identifier_names
  very_active,
}

/// `profiles.goal_type`.
enum GoalType { lose, maintain, gain }

/// Whether a catalog row comes from the bundled data, Open Food Facts or an
/// admin (`foods_global.source`).
enum FoodSource { tkpi, off, admin }

/// `foods_global` vs `foods_user` (`entries.food_type`, `favorites.food_type`).
enum FoodType { global, user }

/// `entries.meal`.
enum Meal { breakfast, lunch, dinner, snack }

/// `entries.source`.
enum EntrySource { manual, barcode, ai }

/// `entitlements.tier`.
enum EntitlementTier { free, pro }

/// Operation a queued outbox row describes (`outbox.op`).
enum OutboxOp { insert, update, delete }
