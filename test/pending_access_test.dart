import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';
import 'package:vetdosis_pro/modules/auth/presentation/auth_view_model.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/offline/data/local_store.dart';
import 'package:vetdosis_pro/modules/pending/data/pending_access.dart';
import 'support/fake_auth.dart';

void main() {
  test(
    'membership expiry and identity/role changes invalidate pending access',
    () async {
      final db = await databaseFactoryMemory.openDatabase('pending-access');
      addTearDown(db.close);
      final repo = FakeAuth();
      addTearDown(repo.controller.close);
      var now = DateTime.utc(2026, 12, 10);
      final auth = AuthViewModel(repo, cache: LocalStore(db), now: () => now);
      addTearDown(auth.dispose);
      await auth.start();
      final access = PendingAccess(auth);
      expect(await access.verify(), const Duration(hours: 24));
      now = now.add(const Duration(hours: 24));
      await expectLater(access.verify(), throwsStateError);
      now = now.subtract(const Duration(hours: 24));
      auth.active = const ClinicMembership(
        userId: 'user-a',
        clinicId: 'b',
        clinicName: 'B',
        role: ClinicRole.auxiliar,
      );
      expect(access.current, isFalse);
      auth.active = const ClinicMembership(
        userId: 'user-a',
        clinicId: 'a',
        clinicName: 'A',
        role: ClinicRole.recepcion,
      );
      await expectLater(access.verify(), throwsStateError);
      auth.active = member;
      repo.userId = 'other';
      expect(access.current, isFalse);
      await expectLater(access.verify(), throwsStateError);
    },
  );

  test(
    'signed in without verified cache does not authorize local recovery',
    () async {
      final repo = FakeAuth();
      final auth = AuthViewModel(repo);
      await auth.start();
      await expectLater(PendingAccess(auth).verify(), throwsStateError);
      auth.dispose();
      await repo.controller.close();
    },
  );
}
