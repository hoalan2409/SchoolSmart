class User {
  const User({
    required this.id,
    required this.username,
    required this.fullName,
    required this.role,
    this.isActive = true,
  });

  factory User.fromJson(Map<String, dynamic> json) => User(
    id: json['id'] as String,
    username: json['username'] as String,
    fullName: json['full_name'] as String,
    role: json['role'] as String,
    isActive: json['is_active'] as bool? ?? true,
  );

  final String id;
  final String username;
  final String fullName;
  final String role;
  final bool isActive;

  bool get isAdmin => role == 'admin';

  Map<String, dynamic> toJson() => {
    'id': id,
    'username': username,
    'full_name': fullName,
    'role': role,
    'is_active': isActive,
  };
}

class SchoolClass {
  const SchoolClass(this.id, this.name, this.isActive, this.studentCount);

  factory SchoolClass.fromJson(Map<String, dynamic> json) => SchoolClass(
    json['id'] as String,
    json['name'] as String,
    json['is_active'] as bool,
    json['student_count'] as int,
  );

  final String id;
  final String name;
  final bool isActive;
  final int studentCount;
}

class StudentDetails {
  const StudentDetails({
    required this.fullName,
    required this.classId,
    this.id = '',
    this.code = '',
    this.dateOfBirth,
    this.email,
    this.phone,
    this.address,
    this.parentName,
    this.parentPhone,
    this.parentEmail,
    this.consentGuardian,
    this.faceCount = 0,
  });

  factory StudentDetails.fromJson(Map<String, dynamic> json) => StudentDetails(
    id: json['id'] as String,
    code: json['code'] as String,
    fullName: json['full_name'] as String,
    classId: json['class_id'] as String,
    dateOfBirth: json['date_of_birth'] as String?,
    email: json['email'] as String?,
    phone: json['phone'] as String?,
    address: json['address'] as String?,
    parentName: json['parent_name'] as String?,
    parentPhone: json['parent_phone'] as String?,
    parentEmail: json['parent_email'] as String?,
    consentGuardian: json['consent_guardian'] as String?,
    faceCount: json['face_count'] as int,
  );

  final String id;
  final String code;
  final String fullName;
  final String classId;
  final String? dateOfBirth;
  final String? email;
  final String? phone;
  final String? address;
  final String? parentName;
  final String? parentPhone;
  final String? parentEmail;
  final String? consentGuardian;
  final int faceCount;

  Map<String, dynamic> toInput() => {
    'full_name': fullName,
    'class_id': classId,
    'date_of_birth': dateOfBirth,
    'email': email,
    'phone': phone,
    'address': address,
    'parent_name': parentName,
    'parent_phone': parentPhone,
    'parent_email': parentEmail,
  };
}

class ReportRow {
  const ReportRow({
    required this.code,
    required this.fullName,
    required this.present,
    required this.late,
    required this.absent,
    required this.excused,
  });

  factory ReportRow.fromJson(Map<String, dynamic> json) => ReportRow(
    code: json['code'] as String,
    fullName: json['full_name'] as String,
    present: json['present'] as int,
    late: json['late'] as int,
    absent: json['absent'] as int,
    excused: json['excused'] as int,
  );

  final String code;
  final String fullName;
  final int present;
  final int late;
  final int absent;
  final int excused;

  int get recorded => present + late + absent + excused;
}

class ClassReport {
  const ClassReport(this.days, this.rows);

  final int days;
  final List<ReportRow> rows;
}
