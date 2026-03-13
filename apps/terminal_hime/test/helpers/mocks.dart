import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:mocktail/mocktail.dart';
import 'package:terminal_hime/data/local/database.dart';

class MockFlutterSecureStorage extends Mock implements FlutterSecureStorage {}

class MockAppDatabase extends Mock implements AppDatabase {}
