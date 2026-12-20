// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'local_invites_dao.dart';

// ignore_for_file: type=lint
mixin _$LocalInvitesDaoMixin on DatabaseAccessor<AppDatabase> {
  $LocalInvitesTable get localInvites => attachedDatabase.localInvites;
  LocalInvitesDaoManager get managers => LocalInvitesDaoManager(this);
}

class LocalInvitesDaoManager {
  final _$LocalInvitesDaoMixin _db;
  LocalInvitesDaoManager(this._db);
  $$LocalInvitesTableTableManager get localInvites =>
      $$LocalInvitesTableTableManager(_db.attachedDatabase, _db.localInvites);
}
