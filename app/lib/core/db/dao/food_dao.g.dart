// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'food_dao.dart';

// ignore_for_file: type=lint
mixin _$FoodDaoMixin on DatabaseAccessor<AppDatabase> {
  $FoodsGlobalTable get foodsGlobal => attachedDatabase.foodsGlobal;
  $FoodsUserTable get foodsUser => attachedDatabase.foodsUser;
  FoodDaoManager get managers => FoodDaoManager(this);
}

class FoodDaoManager {
  final _$FoodDaoMixin _db;
  FoodDaoManager(this._db);
  $$FoodsGlobalTableTableManager get foodsGlobal =>
      $$FoodsGlobalTableTableManager(_db.attachedDatabase, _db.foodsGlobal);
  $$FoodsUserTableTableManager get foodsUser =>
      $$FoodsUserTableTableManager(_db.attachedDatabase, _db.foodsUser);
}
