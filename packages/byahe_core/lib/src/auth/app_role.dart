/// Account roles. Same names as `core.app_role` in the database.
enum AppRole {
  customer,
  deliveryRider,
  merchant,
  csr,
  adminManager,
  adminExecutive,
  superAdmin;

  /// Database / JWT name, for example `delivery_rider`.
  String get wire => switch (this) {
    AppRole.customer => 'customer',
    AppRole.deliveryRider => 'delivery_rider',
    AppRole.merchant => 'merchant',
    AppRole.csr => 'csr',
    AppRole.adminManager => 'admin_manager',
    AppRole.adminExecutive => 'admin_executive',
    AppRole.superAdmin => 'super_admin',
  };

  /// Plain name for people.
  String get label => switch (this) {
    AppRole.customer => 'Customer',
    AppRole.deliveryRider => 'Delivery rider',
    AppRole.merchant => 'Merchant',
    AppRole.csr => 'Customer support',
    AppRole.adminManager => 'Admin manager',
    AppRole.adminExecutive => 'Admin executive',
    AppRole.superAdmin => 'Super admin',
  };

  static AppRole? fromWire(Object? value) {
    for (final role in AppRole.values) {
      if (role.wire == value) return role;
    }
    return null;
  }

  bool get isStaff => switch (this) {
    AppRole.csr ||
    AppRole.adminManager ||
    AppRole.adminExecutive ||
    AppRole.superAdmin => true,
    _ => false,
  };
}

/// Account status. Same names as `core.account_status`.
enum AccountStatus {
  active,
  pendingReview,
  suspended,
  deleted;

  String get wire => this == pendingReview ? 'pending_review' : name;

  /// Plain words for people, shown beside a role. Every hold is a ban, with
  /// or without an end date.
  String get label => switch (this) {
    AccountStatus.active => 'Active',
    AccountStatus.pendingReview => 'Not approved yet',
    AccountStatus.suspended => 'Banned',
    AccountStatus.deleted => 'Closed',
  };

  static AccountStatus fromWire(Object? value) => switch (value) {
    'active' => AccountStatus.active,
    'pending_review' => AccountStatus.pendingReview,
    'suspended' => AccountStatus.suspended,
    _ => AccountStatus.deleted,
  };
}

/// Which app a role belongs to. One number can hold several roles
/// (Dec 22 2026); the app opened decides which role is used.
enum ByaheApp {
  customer({AppRole.customer}),
  partner({AppRole.deliveryRider}),
  web({
    AppRole.merchant,
    AppRole.csr,
    AppRole.adminManager,
    AppRole.adminExecutive,
    AppRole.superAdmin,
  });

  const ByaheApp(this.roles);

  final Set<AppRole> roles;

  /// The app a role must use.
  static ByaheApp forRole(AppRole role) =>
      ByaheApp.values.firstWhere((app) => app.roles.contains(role));

  String get displayName => switch (this) {
    ByaheApp.customer => 'Byahe365 app',
    ByaheApp.partner => 'Byahe365 Partner app',
    ByaheApp.web => 'Byahe365 Partners website',
  };
}
