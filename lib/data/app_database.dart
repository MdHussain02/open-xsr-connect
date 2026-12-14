import 'package:path_provider/path_provider.dart';
import 'package:sembast/sembast_io.dart';

/// Opens the local-first database. All ride history and settings live on-device.
Future<Database> openAppDatabase() async {
  final dir = await getApplicationDocumentsDirectory();
  final path = '${dir.path}/moto_companion.db';
  return databaseFactoryIo.openDatabase(path);
}
