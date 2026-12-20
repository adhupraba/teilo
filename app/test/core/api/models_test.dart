import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/api/models/models.dart';
import 'package:teilo/core/api/problem.dart';

import 'test_fixtures.dart';

void main() {
  group('response DTO JSON round-trips', () {
    test('NotificationPrefs uses snake_case keys', () {
      final model = NotificationPrefs.fromJson(notificationPrefsJson);
      expect(model.expenseAdded, isTrue);
      expect(model.expenseDeleted, isFalse);
      expect(model.memberJoined, isFalse);
      expect(model.toJson(), notificationPrefsJson);
    });

    test('Profile includes notification_prefs and timestamps', () {
      final model = Profile.fromJson(profileJson);
      expect(model.email, fixtureEmail);
      expect(model.notificationPrefs.expenseUpdated, isTrue);
      expect(model.createdAt, DateTime.utc(2026, 1, 2, 3, 4, 5));
      expect(model.toJson(), profileJson);
    });

    test('PublicProfile omits email and notification prefs', () {
      final model = PublicProfile.fromJson(publicProfileJson);
      expect(model.displayName, 'Ben');
      expect(model.toJson(), publicProfileJson);
      expect(model.toJson().containsKey('email'), isFalse);
    });

    test('Group and GroupWithMemberships include nested memberships', () {
      expect(Group.fromJson(groupJson).toJson(), groupJson);
      final withMemberships = GroupWithMemberships.fromJson(
        groupWithMembershipsJson,
      );
      expect(withMemberships.memberships.single.role, 'owner');
      expect(withMemberships.toJson(), groupWithMembershipsJson);
    });

    test('GroupMember keeps nullable left_at', () {
      final model = GroupMember.fromJson(groupMemberJson);
      expect(model.leftAt, isNull);
      expect(model.toJson(), groupMemberJson);
    });

    test('Expense parses payers, splits and nullable notes', () {
      final model = Expense.fromJson(expenseJson);
      expect(model.amountMinor, 2500);
      expect(model.notes, isNull);
      expect(model.payers.single.amountMinor, 2500);
      expect(model.splits.single.inputValue, 500000);
      expect(model.toJson(), expenseJson);
    });

    test('Settlement parses nullable note', () {
      final model = Settlement.fromJson(settlementJson);
      expect(model.note, isNull);
      expect(model.toJson(), settlementJson);
    });

    test('Comment, Activity and Device round-trip', () {
      final comment = Comment.fromJson(commentJson);
      expect(comment.body, 'Split evenly?');
      expect(comment.toJson(), commentJson);

      final activity = Activity.fromJson(activityJson);
      expect(activity.payload, {'split_mode': 'equal'});
      expect(activity.settlementId, isNull);
      expect(activity.toJson(), activityJson);

      expect(Device.fromJson(deviceJson).toJson(), deviceJson);
    });

    test('DeletedEntity requires deleted=true and version', () {
      final model = DeletedEntity.fromJson(deletedEntityJson);
      expect(model.deleted, isTrue);
      expect(model.version, 2);
      expect(model.toJson(), deletedEntityJson);
    });

    test('Invite DTOs preserve nested profiles and token fields', () {
      final preview = InvitePreview.fromJson(invitePreviewJson);
      expect(preview.inviter.displayName, 'Ben');
      expect(preview.members, hasLength(1));
      expect(preview.toJson(), invitePreviewJson);

      final list = InviteListResponse.fromJson(inviteListResponseJson);
      expect(list.invites.single.uses, 1);
      expect(list.toJson(), inviteListResponseJson);

      final create = InviteCreateResponse.fromJson(inviteCreateResponseJson);
      expect(create.token, 'synthetic-invite-token');
      expect(create.toJson(), inviteCreateResponseJson);

      final accept = InviteAcceptResponse.fromJson(inviteAcceptResponseJson);
      expect(accept.membership.groupId, groupMemberJson['group_id']);
      expect(accept.toJson(), inviteAcceptResponseJson);
    });

    test('Sync DTOs round-trip changes and snapshots', () {
      final change = SyncChange.fromJson(syncChangeJson);
      expect(change.seq, 42);
      expect(change.data, isNotNull);
      expect(change.toJson(), syncChangeJson);

      final pull = SyncPullResponse.fromJson(syncPullResponseJson);
      expect(pull.cursor, 42);
      expect(pull.hasMore, isFalse);
      expect(pull.toJson(), syncPullResponseJson);

      final bootstrap = BootstrapResponse.fromJson(bootstrapResponseJson);
      expect(bootstrap.me.email, fixtureEmail);
      expect(bootstrap.groups.single.memberships, hasLength(1));
      expect(bootstrap.toJson(), bootstrapResponseJson);

      final snapshot = SnapshotResponse.fromJson(snapshotResponseJson);
      expect(snapshot.group.id, groupJson['id']);
      expect(snapshot.toJson(), snapshotResponseJson);

      final activityList = ActivityListResponse.fromJson(
        activityListResponseJson,
      );
      expect(activityList.items.single.type, 'expense_added');
      expect(activityList.nextBefore, isNull);
      expect(activityList.toJson(), activityListResponseJson);
    });
  });

  group('request DTO JSON serialization', () {
    test('UpdateMeRequest matches contract keys', () {
      final model = UpdateMeRequest.fromJson(updateMeRequestJson);
      expect(model.baseVersion, 3);
      expect(model.toJson(), updateMeRequestJson);
    });

    test('group request bodies match contract keys', () {
      expect(
        CreateGroupRequest.fromJson(createGroupRequestJson).toJson(),
        createGroupRequestJson,
      );
      expect(
        UpdateGroupRequest.fromJson(updateGroupRequestJson).toJson(),
        updateGroupRequestJson,
      );
      expect(
        AddGroupMemberRequest.fromJson(addGroupMemberRequestJson).toJson(),
        addGroupMemberRequestJson,
      );
      expect(
        UpdateMyMembershipRequest.fromJson(updateMyMembershipRequestJson)
            .toJson(),
        updateMyMembershipRequestJson,
      );
      expect(
        InviteCreateRequest.fromJson(inviteCreateRequestJson).toJson(),
        inviteCreateRequestJson,
      );
    });

    test('InviteCreateRequest omits absent optional fields', () {
      const model = InviteCreateRequest(expiresInDays: 7);
      expect(model.toJson(), {'expires_in_days': 7});

      const empty = InviteCreateRequest();
      expect(empty.toJson(), isEmpty);
    });

    test('expense request bodies match contract keys', () {
      final create = CreateExpenseRequest.fromJson(createExpenseRequestJson);
      expect(create.notes, isNull);
      expect(create.toJson(), createExpenseRequestJson);

      final update = UpdateExpenseRequest.fromJson(updateExpenseRequestJson);
      expect(update.baseVersion, 1);
      expect(update.toJson(), updateExpenseRequestJson);

      expect(
        ExpensePayerInput.fromJson(expensePayerInputJson).toJson(),
        expensePayerInputJson,
      );
      expect(
        ExpenseSplitInput.fromJson(expenseSplitInputJson).toJson(),
        expenseSplitInputJson,
      );
    });

    test(
      'settlement, comment and device request bodies match contract keys',
      () {
        expect(
          CreateSettlementRequest.fromJson(createSettlementRequestJson)
              .toJson(),
          createSettlementRequestJson,
        );
        expect(
          UpdateSettlementRequest.fromJson(updateSettlementRequestJson)
              .toJson(),
          updateSettlementRequestJson,
        );
        expect(
          CreateCommentRequest.fromJson(createCommentRequestJson).toJson(),
          createCommentRequestJson,
        );
        expect(
          UpdateCommentRequest.fromJson(updateCommentRequestJson).toJson(),
          updateCommentRequestJson,
        );
        expect(
          RegisterDeviceRequest.fromJson(registerDeviceRequestJson).toJson(),
          registerDeviceRequestJson,
        );
      },
    );

    test('nullable optional fields parse when omitted', () {
      final split = ExpenseSplitInput.fromJson({
        'user_id': 'user-1',
        'amount_minor': 0,
      });
      expect(split.inputValue, isNull);
      expect(split.toJson(), {'user_id': 'user-1', 'amount_minor': 0});

      final expense = Expense.fromJson({...expenseJson, 'notes': null});
      expect(expense.notes, isNull);
    });
  });

  group('Problem RFC 9457', () {
    test('parses allowed fields and round-trips', () {
      final problem = Problem.fromJson(problemJson);
      expect(problem.type, 'https://teilo.app/problems/conflict_version');
      expect(problem.title, 'Conflict');
      expect(problem.status, 409);
      expect(problem.code, 'conflict_version');
      expect(problem.errors!.single.field, 'base_version');
      expect(problem.errors!.single.message, 'Out of date');
      expect(problem.actorId, problemJson['actor_id']);
      expect(problem.currentVersion, 3);
      expect(problem.currentDeleted, isFalse);
      expect(problem.toJson(), problemJson);
    });

    test('ignores unknown resource fields and never serializes them', () {
      final problem = Problem.fromJson({
        ...problemJson,
        'email': 'ava@example.com',
        'description': 'Secret description',
        'amount_minor': 999,
      });
      expect(problem.toJson().keys.toSet(), <String>{
        'type',
        'title',
        'status',
        'code',
        'detail',
        'errors',
        'actor_id',
        'current_version',
        'current_deleted',
      });
      expect(problem.toJson().values.contains('ava@example.com'), isFalse);
      expect(problem.toJson().values.contains('Secret description'), isFalse);
    });

    test('optional fields default to null', () {
      final problem = Problem.fromJson({
        'type': 'about:blank',
        'title': 'Not found',
        'status': 404,
        'code': 'not_found',
      });
      expect(problem.detail, isNull);
      expect(problem.errors, isNull);
      expect(problem.actorId, isNull);
      expect(problem.currentVersion, isNull);
      expect(problem.currentDeleted, isNull);
    });
  });
}
