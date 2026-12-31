import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_vi.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('vi'),
  ];

  /// No description provided for @absent.
  ///
  /// In en, this message translates to:
  /// **'Absent'**
  String get absent;

  /// No description provided for @accountHint.
  ///
  /// In en, this message translates to:
  /// **'Accounts are created by your school administrator.'**
  String get accountHint;

  /// No description provided for @activate.
  ///
  /// In en, this message translates to:
  /// **'Activate'**
  String get activate;

  /// No description provided for @addNewGrade.
  ///
  /// In en, this message translates to:
  /// **'Add New Grade'**
  String get addNewGrade;

  /// No description provided for @addNewStudent.
  ///
  /// In en, this message translates to:
  /// **'Add New Student'**
  String get addNewStudent;

  /// No description provided for @addUser.
  ///
  /// In en, this message translates to:
  /// **'Add teacher'**
  String get addUser;

  /// No description provided for @address.
  ///
  /// In en, this message translates to:
  /// **'Address'**
  String get address;

  /// No description provided for @admin.
  ///
  /// In en, this message translates to:
  /// **'Administrator'**
  String get admin;

  /// No description provided for @allGrades.
  ///
  /// In en, this message translates to:
  /// **'All Grades'**
  String get allGrades;

  /// No description provided for @alreadyMarked.
  ///
  /// In en, this message translates to:
  /// **'{name} is already marked'**
  String alreadyMarked(String name);

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'SchoolSmart'**
  String get appTitle;

  /// No description provided for @archive.
  ///
  /// In en, this message translates to:
  /// **'Archive'**
  String get archive;

  /// No description provided for @areYouSureYouWantToDeleteStudent.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete {studentName}? This action cannot be undone.'**
  String areYouSureYouWantToDeleteStudent(String studentName);

  /// No description provided for @attendance.
  ///
  /// In en, this message translates to:
  /// **'Attendance'**
  String get attendance;

  /// No description provided for @attendanceRate.
  ///
  /// In en, this message translates to:
  /// **'Attendance Rate'**
  String get attendanceRate;

  /// No description provided for @cameraDenied.
  ///
  /// In en, this message translates to:
  /// **'Camera access is denied. Enable it in system settings.'**
  String get cameraDenied;

  /// No description provided for @cameraUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The camera is unavailable.'**
  String get cameraUnavailable;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @captureAgain.
  ///
  /// In en, this message translates to:
  /// **'Capture again'**
  String get captureAgain;

  /// No description provided for @captureHint.
  ///
  /// In en, this message translates to:
  /// **'Good. Turn your head slightly.'**
  String get captureHint;

  /// No description provided for @changePassword.
  ///
  /// In en, this message translates to:
  /// **'Change password'**
  String get changePassword;

  /// No description provided for @confirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get confirm;

  /// No description provided for @consentBody.
  ///
  /// In en, this message translates to:
  /// **'The app stores a numeric template of the face, not photos. It is encrypted, used only for attendance, and can be erased at any time.'**
  String get consentBody;

  /// No description provided for @consentConfirm.
  ///
  /// In en, this message translates to:
  /// **'The guardian has agreed to face recognition for this student.'**
  String get consentConfirm;

  /// No description provided for @consentTitle.
  ///
  /// In en, this message translates to:
  /// **'Guardian consent'**
  String get consentTitle;

  /// No description provided for @currentPassword.
  ///
  /// In en, this message translates to:
  /// **'Current password'**
  String get currentPassword;

  /// No description provided for @dark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get dark;

  /// No description provided for @dateOfBirth.
  ///
  /// In en, this message translates to:
  /// **'Date of Birth'**
  String get dateOfBirth;

  /// No description provided for @daysRecorded.
  ///
  /// In en, this message translates to:
  /// **'{count} days recorded'**
  String daysRecorded(int count);

  /// No description provided for @deactivate.
  ///
  /// In en, this message translates to:
  /// **'Deactivate'**
  String get deactivate;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @deleteStudent.
  ///
  /// In en, this message translates to:
  /// **'Delete Student'**
  String get deleteStudent;

  /// No description provided for @edit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get edit;

  /// No description provided for @email.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get email;

  /// No description provided for @enrollAgain.
  ///
  /// In en, this message translates to:
  /// **'Enroll again'**
  String get enrollAgain;

  /// No description provided for @enrollFace.
  ///
  /// In en, this message translates to:
  /// **'Enroll face'**
  String get enrollFace;

  /// No description provided for @eraseFace.
  ///
  /// In en, this message translates to:
  /// **'Erase face data'**
  String get eraseFace;

  /// No description provided for @eraseFaceMessage.
  ///
  /// In en, this message translates to:
  /// **'The face templates and consent will be erased from the server and from devices at their next sync.'**
  String get eraseFaceMessage;

  /// No description provided for @errorBadCredentials.
  ///
  /// In en, this message translates to:
  /// **'Incorrect username or password.'**
  String get errorBadCredentials;

  /// No description provided for @errorNoAccess.
  ///
  /// In en, this message translates to:
  /// **'Not found, or you do not have access.'**
  String get errorNoAccess;

  /// No description provided for @errorOffline.
  ///
  /// In en, this message translates to:
  /// **'No connection to the server.'**
  String get errorOffline;

  /// No description provided for @errorSessionExpired.
  ///
  /// In en, this message translates to:
  /// **'Your session has ended. Please sign in again.'**
  String get errorSessionExpired;

  /// No description provided for @errorTooManyAttempts.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Try again in 15 minutes.'**
  String get errorTooManyAttempts;

  /// No description provided for @errorUnexpected.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong.'**
  String get errorUnexpected;

  /// No description provided for @excused.
  ///
  /// In en, this message translates to:
  /// **'Excused'**
  String get excused;

  /// No description provided for @faceBright.
  ///
  /// In en, this message translates to:
  /// **'Too bright'**
  String get faceBright;

  /// No description provided for @faceCloser.
  ///
  /// In en, this message translates to:
  /// **'Move closer'**
  String get faceCloser;

  /// No description provided for @faceConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Confirmed'**
  String get faceConfirmed;

  /// No description provided for @faceDark.
  ///
  /// In en, this message translates to:
  /// **'Too dark'**
  String get faceDark;

  /// No description provided for @faceEngineFailed.
  ///
  /// In en, this message translates to:
  /// **'Face recognition could not start.'**
  String get faceEngineFailed;

  /// No description provided for @faceEnrolled.
  ///
  /// In en, this message translates to:
  /// **'Face enrolled. Consent given by {guardian}.'**
  String faceEnrolled(String guardian);

  /// No description provided for @faceMultiple.
  ///
  /// In en, this message translates to:
  /// **'One person at a time'**
  String get faceMultiple;

  /// No description provided for @faceNone.
  ///
  /// In en, this message translates to:
  /// **'Look at the camera'**
  String get faceNone;

  /// No description provided for @faceNotEnrolled.
  ///
  /// In en, this message translates to:
  /// **'No face enrolled.'**
  String get faceNotEnrolled;

  /// No description provided for @faceNotLive.
  ///
  /// In en, this message translates to:
  /// **'A live face is required'**
  String get faceNotLive;

  /// No description provided for @faceStill.
  ///
  /// In en, this message translates to:
  /// **'Hold still'**
  String get faceStill;

  /// No description provided for @faceStraight.
  ///
  /// In en, this message translates to:
  /// **'Look straight ahead'**
  String get faceStraight;

  /// No description provided for @faceUnknown.
  ///
  /// In en, this message translates to:
  /// **'Not recognized'**
  String get faceUnknown;

  /// No description provided for @faceVerifying.
  ///
  /// In en, this message translates to:
  /// **'Verifying…'**
  String get faceVerifying;

  /// No description provided for @grade.
  ///
  /// In en, this message translates to:
  /// **'Grade'**
  String get grade;

  /// No description provided for @greeting.
  ///
  /// In en, this message translates to:
  /// **'Hello, {name}'**
  String greeting(String name);

  /// No description provided for @guardianName.
  ///
  /// In en, this message translates to:
  /// **'Guardian name'**
  String get guardianName;

  /// No description provided for @inactive.
  ///
  /// In en, this message translates to:
  /// **'Inactive'**
  String get inactive;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @lastSynced.
  ///
  /// In en, this message translates to:
  /// **'Last synced {time}'**
  String lastSynced(DateTime time);

  /// No description provided for @late.
  ///
  /// In en, this message translates to:
  /// **'Late'**
  String get late;

  /// No description provided for @light.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get light;

  /// No description provided for @logout.
  ///
  /// In en, this message translates to:
  /// **'Logout'**
  String get logout;

  /// No description provided for @logoutMessage.
  ///
  /// In en, this message translates to:
  /// **'Data on this device will be erased.'**
  String get logoutMessage;

  /// No description provided for @logoutUnsent.
  ///
  /// In en, this message translates to:
  /// **'{count} records have not been sent and will be lost.'**
  String logoutUnsent(int count);

  /// No description provided for @manageClasses.
  ///
  /// In en, this message translates to:
  /// **'Manage classes'**
  String get manageClasses;

  /// No description provided for @manageUsers.
  ///
  /// In en, this message translates to:
  /// **'Manage accounts'**
  String get manageUsers;

  /// No description provided for @markRestAbsent.
  ///
  /// In en, this message translates to:
  /// **'Mark the rest absent'**
  String get markRestAbsent;

  /// No description provided for @markedAs.
  ///
  /// In en, this message translates to:
  /// **'{name}: {status}'**
  String markedAs(String name, String status);

  /// No description provided for @name.
  ///
  /// In en, this message translates to:
  /// **'Full name'**
  String get name;

  /// No description provided for @neverSynced.
  ///
  /// In en, this message translates to:
  /// **'Not synced yet'**
  String get neverSynced;

  /// No description provided for @newPassword.
  ///
  /// In en, this message translates to:
  /// **'New password (at least 10 characters)'**
  String get newPassword;

  /// No description provided for @noClasses.
  ///
  /// In en, this message translates to:
  /// **'No classes assigned to you yet.'**
  String get noClasses;

  /// No description provided for @noEnrolledFaces.
  ///
  /// In en, this message translates to:
  /// **'No student in this class has an enrolled face.'**
  String get noEnrolledFaces;

  /// No description provided for @noStudentsFound.
  ///
  /// In en, this message translates to:
  /// **'No students found'**
  String get noStudentsFound;

  /// No description provided for @notMarked.
  ///
  /// In en, this message translates to:
  /// **'Not marked'**
  String get notMarked;

  /// No description provided for @overview.
  ///
  /// In en, this message translates to:
  /// **'Overview'**
  String get overview;

  /// No description provided for @parentEmail.
  ///
  /// In en, this message translates to:
  /// **'Parent Email'**
  String get parentEmail;

  /// No description provided for @parentName.
  ///
  /// In en, this message translates to:
  /// **'Parent Name'**
  String get parentName;

  /// No description provided for @parentPhone.
  ///
  /// In en, this message translates to:
  /// **'Parent Phone'**
  String get parentPhone;

  /// No description provided for @password.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get password;

  /// No description provided for @phone.
  ///
  /// In en, this message translates to:
  /// **'Phone'**
  String get phone;

  /// No description provided for @present.
  ///
  /// In en, this message translates to:
  /// **'Present'**
  String get present;

  /// No description provided for @rejectedByServer.
  ///
  /// In en, this message translates to:
  /// **'rejected by the server'**
  String get rejectedByServer;

  /// No description provided for @rejectedRecords.
  ///
  /// In en, this message translates to:
  /// **'{count} records were rejected by the server'**
  String rejectedRecords(int count);

  /// No description provided for @reports.
  ///
  /// In en, this message translates to:
  /// **'Reports'**
  String get reports;

  /// No description provided for @resetPassword.
  ///
  /// In en, this message translates to:
  /// **'Reset password'**
  String get resetPassword;

  /// No description provided for @restore.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get restore;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @scanFaces.
  ///
  /// In en, this message translates to:
  /// **'Scan faces'**
  String get scanFaces;

  /// No description provided for @searchStudents.
  ///
  /// In en, this message translates to:
  /// **'Search by name or code'**
  String get searchStudents;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @signIn.
  ///
  /// In en, this message translates to:
  /// **'Sign In'**
  String get signIn;

  /// No description provided for @startCapture.
  ///
  /// In en, this message translates to:
  /// **'Start capture'**
  String get startCapture;

  /// No description provided for @studentCode.
  ///
  /// In en, this message translates to:
  /// **'Student Code'**
  String get studentCode;

  /// No description provided for @studentCount.
  ///
  /// In en, this message translates to:
  /// **'{count} students'**
  String studentCount(int count);

  /// No description provided for @studentDetails.
  ///
  /// In en, this message translates to:
  /// **'Student Details'**
  String get studentDetails;

  /// No description provided for @students.
  ///
  /// In en, this message translates to:
  /// **'Students'**
  String get students;

  /// No description provided for @switchCamera.
  ///
  /// In en, this message translates to:
  /// **'Switch camera'**
  String get switchCamera;

  /// No description provided for @syncNow.
  ///
  /// In en, this message translates to:
  /// **'Sync now'**
  String get syncNow;

  /// No description provided for @system.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get system;

  /// No description provided for @takeAttendance.
  ///
  /// In en, this message translates to:
  /// **'Take attendance'**
  String get takeAttendance;

  /// No description provided for @teacher.
  ///
  /// In en, this message translates to:
  /// **'Teacher'**
  String get teacher;

  /// No description provided for @teachersOf.
  ///
  /// In en, this message translates to:
  /// **'Teachers of {name}'**
  String teachersOf(String name);

  /// No description provided for @theme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get theme;

  /// No description provided for @totalStudents.
  ///
  /// In en, this message translates to:
  /// **'Total Students'**
  String get totalStudents;

  /// No description provided for @username.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get username;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'vi'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'vi':
      return AppLocalizationsVi();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
