// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get absent => 'Absent';

  @override
  String get accountHint =>
      'Accounts are created by your school administrator.';

  @override
  String get activate => 'Activate';

  @override
  String get addNewGrade => 'Add New Grade';

  @override
  String get addNewStudent => 'Add New Student';

  @override
  String get addUser => 'Add teacher';

  @override
  String get address => 'Address';

  @override
  String get admin => 'Administrator';

  @override
  String get allGrades => 'All Grades';

  @override
  String alreadyMarked(String name) {
    return '$name is already marked';
  }

  @override
  String get appTitle => 'SchoolSmart';

  @override
  String get archive => 'Archive';

  @override
  String areYouSureYouWantToDeleteStudent(String studentName) {
    return 'Are you sure you want to delete $studentName? This action cannot be undone.';
  }

  @override
  String get attendance => 'Attendance';

  @override
  String get attendanceRate => 'Attendance Rate';

  @override
  String get cameraDenied =>
      'Camera access is denied. Enable it in system settings.';

  @override
  String get cameraUnavailable => 'The camera is unavailable.';

  @override
  String get cancel => 'Cancel';

  @override
  String get captureAgain => 'Capture again';

  @override
  String get captureHint => 'Good. Turn your head slightly.';

  @override
  String get changePassword => 'Change password';

  @override
  String get confirm => 'Confirm';

  @override
  String get consentBody =>
      'The app stores a numeric template of the face, not photos. It is encrypted, used only for attendance, and can be erased at any time.';

  @override
  String get consentConfirm =>
      'The guardian has agreed to face recognition for this student.';

  @override
  String get consentTitle => 'Guardian consent';

  @override
  String get currentPassword => 'Current password';

  @override
  String get dark => 'Dark';

  @override
  String get dateOfBirth => 'Date of Birth';

  @override
  String daysRecorded(int count) {
    return '$count days recorded';
  }

  @override
  String get deactivate => 'Deactivate';

  @override
  String get delete => 'Delete';

  @override
  String get deleteStudent => 'Delete Student';

  @override
  String get edit => 'Edit';

  @override
  String get email => 'Email';

  @override
  String get enrollAgain => 'Enroll again';

  @override
  String get enrollFace => 'Enroll face';

  @override
  String get eraseFace => 'Erase face data';

  @override
  String get eraseFaceMessage =>
      'The face templates and consent will be erased from the server and from devices at their next sync.';

  @override
  String get errorBadCredentials => 'Incorrect username or password.';

  @override
  String get errorNoAccess => 'Not found, or you do not have access.';

  @override
  String get errorOffline => 'No connection to the server.';

  @override
  String get errorSessionExpired =>
      'Your session has ended. Please sign in again.';

  @override
  String get errorTooManyAttempts =>
      'Too many attempts. Try again in 15 minutes.';

  @override
  String get errorUnexpected => 'Something went wrong.';

  @override
  String get excused => 'Excused';

  @override
  String get faceBright => 'Too bright';

  @override
  String get faceCloser => 'Move closer';

  @override
  String get faceConfirmed => 'Confirmed';

  @override
  String get faceDark => 'Too dark';

  @override
  String get faceEngineFailed => 'Face recognition could not start.';

  @override
  String faceEnrolled(String guardian) {
    return 'Face enrolled. Consent given by $guardian.';
  }

  @override
  String get faceMultiple => 'One person at a time';

  @override
  String get faceNone => 'Look at the camera';

  @override
  String get faceNotEnrolled => 'No face enrolled.';

  @override
  String get faceNotLive => 'A live face is required';

  @override
  String get faceStill => 'Hold still';

  @override
  String get faceStraight => 'Look straight ahead';

  @override
  String get faceUnknown => 'Not recognized';

  @override
  String get faceVerifying => 'Verifying…';

  @override
  String get grade => 'Grade';

  @override
  String greeting(String name) {
    return 'Hello, $name';
  }

  @override
  String get guardianName => 'Guardian name';

  @override
  String get inactive => 'Inactive';

  @override
  String get language => 'Language';

  @override
  String lastSynced(DateTime time) {
    final intl.DateFormat timeDateFormat = intl.DateFormat.Hm(localeName);
    final String timeString = timeDateFormat.format(time);

    return 'Last synced $timeString';
  }

  @override
  String get late => 'Late';

  @override
  String get light => 'Light';

  @override
  String get logout => 'Logout';

  @override
  String get logoutMessage => 'Data on this device will be erased.';

  @override
  String logoutUnsent(int count) {
    return '$count records have not been sent and will be lost.';
  }

  @override
  String get manageClasses => 'Manage classes';

  @override
  String get manageUsers => 'Manage accounts';

  @override
  String get markRestAbsent => 'Mark the rest absent';

  @override
  String markedAs(String name, String status) {
    return '$name: $status';
  }

  @override
  String get name => 'Full name';

  @override
  String get neverSynced => 'Not synced yet';

  @override
  String get newPassword => 'New password (at least 10 characters)';

  @override
  String get noClasses => 'No classes assigned to you yet.';

  @override
  String get noEnrolledFaces =>
      'No student in this class has an enrolled face.';

  @override
  String get noStudentsFound => 'No students found';

  @override
  String get notMarked => 'Not marked';

  @override
  String get overview => 'Overview';

  @override
  String get parentEmail => 'Parent Email';

  @override
  String get parentName => 'Parent Name';

  @override
  String get parentPhone => 'Parent Phone';

  @override
  String get password => 'Password';

  @override
  String get phone => 'Phone';

  @override
  String get present => 'Present';

  @override
  String get rejectedByServer => 'rejected by the server';

  @override
  String rejectedRecords(int count) {
    return '$count records were rejected by the server';
  }

  @override
  String get reports => 'Reports';

  @override
  String get resetPassword => 'Reset password';

  @override
  String get restore => 'Restore';

  @override
  String get retry => 'Retry';

  @override
  String get save => 'Save';

  @override
  String get scanFaces => 'Scan faces';

  @override
  String get searchStudents => 'Search by name or code';

  @override
  String get settings => 'Settings';

  @override
  String get signIn => 'Sign In';

  @override
  String get startCapture => 'Start capture';

  @override
  String get studentCode => 'Student Code';

  @override
  String studentCount(int count) {
    return '$count students';
  }

  @override
  String get studentDetails => 'Student Details';

  @override
  String get students => 'Students';

  @override
  String get switchCamera => 'Switch camera';

  @override
  String get syncNow => 'Sync now';

  @override
  String get system => 'System';

  @override
  String get takeAttendance => 'Take attendance';

  @override
  String get teacher => 'Teacher';

  @override
  String teachersOf(String name) {
    return 'Teachers of $name';
  }

  @override
  String get theme => 'Theme';

  @override
  String get totalStudents => 'Total Students';

  @override
  String get username => 'Username';
}
