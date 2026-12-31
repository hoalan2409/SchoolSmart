// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Vietnamese (`vi`).
class AppLocalizationsVi extends AppLocalizations {
  AppLocalizationsVi([String locale = 'vi']) : super(locale);

  @override
  String get absent => 'Vắng mặt';

  @override
  String get accountHint => 'Tài khoản do quản trị viên nhà trường cấp.';

  @override
  String get activate => 'Kích hoạt';

  @override
  String get addNewGrade => 'Thêm Lớp Mới';

  @override
  String get addNewStudent => 'Thêm Học sinh Mới';

  @override
  String get addUser => 'Thêm giáo viên';

  @override
  String get address => 'Địa chỉ';

  @override
  String get admin => 'Quản trị viên';

  @override
  String get allGrades => 'Tất cả Lớp';

  @override
  String alreadyMarked(String name) {
    return '$name đã được điểm danh';
  }

  @override
  String get appTitle => 'SchoolSmart';

  @override
  String get archive => 'Lưu trữ';

  @override
  String areYouSureYouWantToDeleteStudent(String studentName) {
    return 'Bạn có chắc chắn muốn xóa $studentName? Hành động này không thể hoàn tác.';
  }

  @override
  String get attendance => 'Điểm danh';

  @override
  String get attendanceRate => 'Tỷ lệ Điểm danh';

  @override
  String get cameraDenied =>
      'Chưa cấp quyền camera. Hãy bật trong cài đặt hệ thống.';

  @override
  String get cameraUnavailable => 'Không mở được camera.';

  @override
  String get cancel => 'Hủy';

  @override
  String get captureAgain => 'Chụp lại';

  @override
  String get captureHint => 'Tốt. Hãy xoay nhẹ đầu.';

  @override
  String get changePassword => 'Đổi mật khẩu';

  @override
  String get confirm => 'Xác nhận';

  @override
  String get consentBody =>
      'Ứng dụng chỉ lưu mẫu số hóa của khuôn mặt, không lưu ảnh. Mẫu được mã hóa, chỉ dùng để điểm danh và có thể xóa bất cứ lúc nào.';

  @override
  String get consentConfirm =>
      'Phụ huynh đã đồng ý cho học sinh này dùng nhận diện khuôn mặt.';

  @override
  String get consentTitle => 'Sự đồng ý của phụ huynh';

  @override
  String get currentPassword => 'Mật khẩu hiện tại';

  @override
  String get dark => 'Tối';

  @override
  String get dateOfBirth => 'Ngày sinh';

  @override
  String daysRecorded(int count) {
    return '$count ngày có điểm danh';
  }

  @override
  String get deactivate => 'Vô hiệu hóa';

  @override
  String get delete => 'Xóa';

  @override
  String get deleteStudent => 'Xóa Học sinh';

  @override
  String get edit => 'Sửa';

  @override
  String get email => 'Email';

  @override
  String get enrollAgain => 'Đăng ký lại';

  @override
  String get enrollFace => 'Đăng ký khuôn mặt';

  @override
  String get eraseFace => 'Xóa dữ liệu khuôn mặt';

  @override
  String get eraseFaceMessage =>
      'Mẫu khuôn mặt và sự đồng ý sẽ bị xóa trên máy chủ và trên các thiết bị ở lần đồng bộ kế tiếp.';

  @override
  String get errorBadCredentials => 'Sai tên đăng nhập hoặc mật khẩu.';

  @override
  String get errorNoAccess =>
      'Không tìm thấy hoặc bạn không có quyền truy cập.';

  @override
  String get errorOffline => 'Không kết nối được máy chủ.';

  @override
  String get errorSessionExpired =>
      'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.';

  @override
  String get errorTooManyAttempts =>
      'Thử quá nhiều lần. Hãy thử lại sau 15 phút.';

  @override
  String get errorUnexpected => 'Đã có lỗi xảy ra.';

  @override
  String get excused => 'Có phép';

  @override
  String get faceBright => 'Quá sáng';

  @override
  String get faceCloser => 'Lại gần hơn';

  @override
  String get faceConfirmed => 'Đã xác nhận';

  @override
  String get faceDark => 'Quá tối';

  @override
  String get faceEngineFailed => 'Không khởi động được nhận diện khuôn mặt.';

  @override
  String faceEnrolled(String guardian) {
    return 'Đã đăng ký khuôn mặt. Người đồng ý: $guardian.';
  }

  @override
  String get faceMultiple => 'Mỗi lần một người';

  @override
  String get faceNone => 'Hãy nhìn vào camera';

  @override
  String get faceNotEnrolled => 'Chưa đăng ký khuôn mặt.';

  @override
  String get faceNotLive => 'Cần khuôn mặt thật';

  @override
  String get faceStill => 'Giữ yên';

  @override
  String get faceStraight => 'Nhìn thẳng';

  @override
  String get faceUnknown => 'Không nhận ra';

  @override
  String get faceVerifying => 'Đang xác minh…';

  @override
  String get grade => 'Lớp';

  @override
  String greeting(String name) {
    return 'Xin chào, $name';
  }

  @override
  String get guardianName => 'Họ tên phụ huynh';

  @override
  String get inactive => 'Không hoạt động';

  @override
  String get language => 'Ngôn ngữ';

  @override
  String lastSynced(DateTime time) {
    final intl.DateFormat timeDateFormat = intl.DateFormat.Hm(localeName);
    final String timeString = timeDateFormat.format(time);

    return 'Đồng bộ lúc $timeString';
  }

  @override
  String get late => 'Đi muộn';

  @override
  String get light => 'Sáng';

  @override
  String get logout => 'Đăng xuất';

  @override
  String get logoutMessage => 'Dữ liệu trên thiết bị này sẽ bị xóa.';

  @override
  String logoutUnsent(int count) {
    return '$count bản ghi chưa gửi sẽ bị mất.';
  }

  @override
  String get manageClasses => 'Quản lý lớp';

  @override
  String get manageUsers => 'Quản lý tài khoản';

  @override
  String get markRestAbsent => 'Còn lại: vắng';

  @override
  String markedAs(String name, String status) {
    return '$name: $status';
  }

  @override
  String get name => 'Họ và tên';

  @override
  String get neverSynced => 'Chưa đồng bộ';

  @override
  String get newPassword => 'Mật khẩu mới (ít nhất 10 ký tự)';

  @override
  String get noClasses => 'Bạn chưa được phân công lớp nào.';

  @override
  String get noEnrolledFaces =>
      'Lớp này chưa có học sinh nào đăng ký khuôn mặt.';

  @override
  String get noStudentsFound => 'Không tìm thấy học sinh nào';

  @override
  String get notMarked => 'Chưa điểm danh';

  @override
  String get overview => 'Tổng quan';

  @override
  String get parentEmail => 'Email phụ huynh';

  @override
  String get parentName => 'Tên phụ huynh';

  @override
  String get parentPhone => 'SĐT phụ huynh';

  @override
  String get password => 'Mật khẩu';

  @override
  String get phone => 'Số điện thoại';

  @override
  String get present => 'Có mặt';

  @override
  String get rejectedByServer => 'bị máy chủ từ chối';

  @override
  String rejectedRecords(int count) {
    return '$count bản ghi bị máy chủ từ chối';
  }

  @override
  String get reports => 'Báo cáo';

  @override
  String get resetPassword => 'Đặt lại mật khẩu';

  @override
  String get restore => 'Khôi phục';

  @override
  String get retry => 'Thử lại';

  @override
  String get save => 'Lưu';

  @override
  String get scanFaces => 'Quét khuôn mặt';

  @override
  String get searchStudents => 'Tìm theo tên hoặc mã';

  @override
  String get settings => 'Cài đặt';

  @override
  String get signIn => 'Đăng nhập';

  @override
  String get startCapture => 'Bắt đầu chụp';

  @override
  String get studentCode => 'Mã học sinh';

  @override
  String studentCount(int count) {
    return '$count học sinh';
  }

  @override
  String get studentDetails => 'Chi tiết Học sinh';

  @override
  String get students => 'Học sinh';

  @override
  String get switchCamera => 'Đổi camera';

  @override
  String get syncNow => 'Đồng bộ ngay';

  @override
  String get system => 'Hệ thống';

  @override
  String get takeAttendance => 'Điểm danh';

  @override
  String get teacher => 'Giáo viên';

  @override
  String teachersOf(String name) {
    return 'Giáo viên lớp $name';
  }

  @override
  String get theme => 'Giao diện';

  @override
  String get totalStudents => 'Tổng số Học sinh';

  @override
  String get username => 'Tên đăng nhập';
}
