class Business {
  final int id;
  final String name;
  final String businessType;
  final Map<String, dynamic> configuration;
  final int createdAt;

  const Business({
    required this.id,
    required this.name,
    required this.businessType,
    required this.configuration,
    required this.createdAt,
  });

  factory Business.fromJson(Map<String, dynamic> json) => Business(
        id: json['id'] as int,
        name: json['name'] as String,
        businessType: json['business_type'] as String? ?? 'Otro',
        configuration:
            (json['configuration'] as Map?)?.cast<String, dynamic>() ?? {},
        createdAt: json['created_at'] as int? ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'business_type': businessType,
        'configuration': configuration,
        'created_at': createdAt,
      };

  Business copyWith({String? name, String? businessType}) => Business(
        id: id,
        name: name ?? this.name,
        businessType: businessType ?? this.businessType,
        configuration: configuration,
        createdAt: createdAt,
      );
}

class AppUser {
  final int id;
  final int businessId;
  final String name;
  final String email;
  final String role;
  final int createdAt;

  const AppUser({
    required this.id,
    required this.businessId,
    required this.name,
    required this.email,
    required this.role,
    required this.createdAt,
  });

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
        id: json['id'] as int,
        businessId: json['business_id'] as int,
        name: json['name'] as String,
        email: json['email'] as String,
        role: json['role'] as String? ?? 'owner',
        createdAt: json['created_at'] as int? ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'business_id': businessId,
        'name': name,
        'email': email,
        'role': role,
        'created_at': createdAt,
      };
}

class AuthSession {
  final String token;
  final AppUser user;
  final Business business;

  const AuthSession({
    required this.token,
    required this.user,
    required this.business,
  });

  factory AuthSession.fromJson(Map<String, dynamic> json) => AuthSession(
        token: json['access_token'] as String,
        user: AppUser.fromJson(json['user'] as Map<String, dynamic>),
        business: Business.fromJson(json['business'] as Map<String, dynamic>),
      );

  Map<String, dynamic> toJson() => {
        'access_token': token,
        'user': user.toJson(),
        'business': business.toJson(),
      };

  AuthSession copyWith({Business? business}) => AuthSession(
        token: token,
        user: user,
        business: business ?? this.business,
      );
}
