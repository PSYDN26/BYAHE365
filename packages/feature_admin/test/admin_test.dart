import 'package:byahe_core/byahe_core.dart';
import 'package:feature_admin/feature_admin.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('staff levels match core.staff_level()', () {
    expect(staffLevel(AppRole.customer), 0);
    expect(staffLevel(AppRole.merchant), 0);
    expect(staffLevel(AppRole.csr), 1);
    expect(staffLevel(AppRole.adminManager), 2);
    expect(staffLevel(AppRole.adminExecutive), 3);
    expect(staffLevel(AppRole.superAdmin), 4);
  });

  test('account status wire names', () {
    expect(AccountStatus.pendingReview.wire, 'pending_review');
    expect(AccountStatus.fromWire('suspended'), AccountStatus.suspended);
  });
}
