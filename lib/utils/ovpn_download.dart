// Conditional import: web vs io implementations
import 'ovpn_download_io.dart' if (dart.library.html) 'ovpn_download_web.dart';

// Returns the saved path on IO or filename on web; null on failure
Future<String?> downloadOvpn(String user) async {
  return downloadOvpnImpl(user);
}
