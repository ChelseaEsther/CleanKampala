import 'package:flutter/material.dart';

import '../features/citizen/pages/capture_photo_page.dart';
import '../features/citizen/pages/confirm_location_page.dart';
import '../features/citizen/pages/my_reports_page.dart';
import '../features/citizen/pages/report_status_page.dart';
import '../features/citizen/pages/review_report_page.dart';

class AppRoutes {
  // '/' is handled by the app gate in main.dart (intro first time, then the app)
  static const home = '/';
  static const capture = '/capture';
  static const location = '/location';
  static const review = '/review';
  static const status = '/status';
  static const myReports = '/my-reports';

  static Map<String, WidgetBuilder> get table => {
    capture: (_) => const CapturePhotoPage(),
    location: (_) => const ConfirmLocationPage(),
    review: (_) => const ReviewReportPage(),
    status: (_) => const ReportStatusPage(),
    myReports: (_) => const MyReportsPage(),
  };
}