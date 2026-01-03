import 'dart:async';
import 'dart:html' as html;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/foundation.dart' show kDebugMode;

Future<String?> downloadOvpnImpl(String user) async {
  final filename = '$user.ovpn';
  String content;
  try {
    final storage = Supabase.instance.client.storage;
    final response = await storage.from('client_templates').download('ovpn_template.txt');
    content = String.fromCharCodes(response);
  } catch (e) {
    // ignore: avoid_print
    if (kDebugMode) {
      print('Failed to load OVPN template from Supabase: $e');
    }
    return null;
  }
  content = content.replaceAll('{{user}}', user);
  try {
    final blob = html.Blob([content], 'text/plain');
    final url = html.Url.createObjectUrlFromBlob(blob);
    final anchor = html.document.createElement('a') as html.AnchorElement
      ..href = url
      ..download = filename
      ..style.display = 'none';
    html.document.body?.append(anchor);
    anchor.click();
    anchor.remove();
    html.Url.revokeObjectUrl(url);
    return filename;
  } catch (e) {
    // ignore: avoid_print
    if (kDebugMode) {
      print('web download failed: $e');
    }
    return null;
  }
}
