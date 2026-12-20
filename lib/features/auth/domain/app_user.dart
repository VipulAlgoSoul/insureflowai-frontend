import '../../subscriptions/domain/subscription_plan.dart';

/// The signed-in user, mirroring the backend's `UserSerializer`
/// (`apps/users/api/serializers.py`).
///
/// Field names follow the JSON exactly so the mapping stays obvious.
/// `mobile`, `branch` and `agent_code` are all nullable on the model, so they
/// are nullable here too.
class AppUser {
  const AppUser({
    required this.id,
    required this.email,
    required this.firstName,
    required this.lastName,
    required this.role,
    required this.plan,
    this.mobile,
    this.branch,
    this.agentCode,
    this.isActive = true,
    this.branchName,
    this.branchEmail,
    this.profileComplete = true,
  });

  final int id;
  final String email;
  final String firstName;
  final String lastName;
  final String? mobile;
  final UserRole role;
  final SubscriptionPlan plan;
  final Branch? branch;
  final String? agentCode;
  final bool isActive;

  /// Profile first (phase 2): the user's own branch, typed on their profile.
  /// Separate from the old [branch] link, which is going away.
  final String? branchName;

  /// Where inspection reports will be sent. Required: until it is saved,
  /// [profileComplete] is false and the API refuses everything but the
  /// profile itself.
  final String? branchEmail;

  /// The server's `profile_complete`: a branch email is saved. Defaults to
  /// true when absent so a server without profile first does not lock the
  /// app. Not the gate by itself: the server exempts the operator (admin or
  /// superuser) whose flag is still false; see AuthController.needsProfile.
  final bool profileComplete;

  factory AppUser.fromJson(Map<String, dynamic> json) {
    final branchJson = json['branch'];
    return AppUser(
      id: (json['id'] as num?)?.toInt() ?? 0,
      email: json['email'] as String? ?? '',
      firstName: json['first_name'] as String? ?? '',
      lastName: json['last_name'] as String? ?? '',
      mobile: json['mobile'] as String?,
      role: UserRole.fromApi(json['role'] as String?),
      plan: SubscriptionPlan.fromApi(json['subscription_plan'] as String?),
      branch:
          branchJson is Map
              ? Branch.fromJson(Map<String, dynamic>.from(branchJson))
              : null,
      agentCode: json['agent_code'] as String?,
      isActive: json['is_active'] as bool? ?? true,
      branchName: json['branch_name'] as String?,
      branchEmail: json['branch_email'] as String?,
      profileComplete: json['profile_complete'] as bool? ?? true,
    );
  }

  /// Matches the model's `get_full_name()`, falling back to the email so the
  /// UI never shows an empty name.
  String get fullName {
    final name = '$firstName $lastName'.trim();
    return name.isEmpty ? email : name;
  }

  /// First name for the dashboard greeting ("Hi, {{ first_name }} 👋").
  String get greetingName => firstName.isNotEmpty ? firstName : email;

  /// Two-letter avatar initials.
  String get initials {
    final f = firstName.trim();
    final l = lastName.trim();
    if (f.isEmpty && l.isEmpty) {
      return email.isEmpty ? '?' : email.substring(0, 1).toUpperCase();
    }
    if (l.isEmpty) return f.substring(0, 1).toUpperCase();
    if (f.isEmpty) return l.substring(0, 1).toUpperCase();
    return '${f[0]}${l[0]}'.toUpperCase();
  }

  /// The code the backend shows for this user: agents have an agent code,
  /// everyone else is identified by role.
  String? get displayCode => agentCode;

  @override
  String toString() => 'AppUser($id, $email, ${role.apiValue})';
}

/// `CustomUser.Role` on the backend. Since phase 6 (17 Dec 2026) every app
/// user is an agent; admin is the owner's own account. Staff and customer
/// are kept only so an old answer still parses.
enum UserRole {
  admin('admin', 'Admin'),
  staff('staff', 'Staff'),
  agent('agent', 'Agent'),
  customer('customer', 'Customer');

  const UserRole(this.apiValue, this.label);

  final String apiValue;
  final String label;

  /// Unknown/missing roles fall back to `customer` - the backend's own model
  /// default, and the least privileged option.
  static UserRole fromApi(String? value) => values.firstWhere(
    (r) => r.apiValue == value,
    orElse: () => UserRole.customer,
  );

  bool get isAdmin => this == UserRole.admin;
  bool get isStaff => this == UserRole.staff;
  bool get isAgent => this == UserRole.agent;
  bool get isCustomer => this == UserRole.customer;

  /// Mirrors the template gate `user_role == 'agent' or 'staff' or 'admin'`
  /// used for the calculator and renewals nav entries.
  bool get canUseCalculators => this != UserRole.customer;
}

/// `Branch`, as exposed by `BranchSerializer`.
class Branch {
  const Branch({
    required this.id,
    required this.branchCode,
    required this.name,
    this.location,
  });

  final int id;
  final String branchCode;
  final String name;
  final String? location;

  factory Branch.fromJson(Map<String, dynamic> json) => Branch(
    id: (json['id'] as num?)?.toInt() ?? 0,
    branchCode: json['branch_code'] as String? ?? '',
    name: json['name'] as String? ?? '',
    location: json['location'] as String?,
  );

  @override
  String toString() => name.isEmpty ? branchCode : name;
}
