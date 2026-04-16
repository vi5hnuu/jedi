import 'dart:ui';
import 'package:flutter/material.dart';

class Constants {
  // ── Light green palette ──────────────────────────────────────────────────
  static const Color green100 = Color.fromRGBO(214, 239, 216, 1);
  static const Color green200 = Color.fromRGBO(194, 255, 199, 1);
  static const Color green300 = Color.fromRGBO(158, 223, 156, 1);
  static const Color green400 = Color.fromRGBO(98, 130, 93, 1);
  static const Color green500 = Color.fromRGBO(82, 110, 72, 1);
  static const Color green600 = Color.fromRGBO(31, 69, 41, 1);

  // ── Dark theme palette ───────────────────────────────────────────────────
  static const Color darkBg       = Color(0xFF0D1B0F);
  static const Color darkSurface  = Color(0xFF1A2E1C);
  static const Color darkAppBar   = Color(0xFF1A3320);
  static const Color darkCard     = Color(0xFF1F3823);
  static const Color darkText     = Color(0xFFD4EDDA);
  static const Color darkSubtext  = Color(0xFF81C784);
  static const Color darkGreen    = Color(0xFF4CAF50);
  static const Color darkGreenLt  = Color(0xFF66BB6A);
  static const Color darkBorder   = Color(0xFF2E5733);

  // ── JSON Syntax highlight – light mode ───────────────────────────────────
  static const Color syntaxKeyLight    = Color(0xFF1565C0); // deep blue
  static const Color syntaxStringLight = Color(0xFF2E7D32); // dark green
  static const Color syntaxNumberLight = Color(0xFFE65100); // orange
  static const Color syntaxBoolLight   = Color(0xFF6A1B9A); // purple
  static const Color syntaxNullLight   = Color(0xFFC62828); // red
  static const Color syntaxBracketLight= Color(0xFF0277BD); // teal
  static const Color syntaxCommaLight  = Color(0xFF546E7A); // blue-grey

  // ── JSON Syntax highlight – dark mode ────────────────────────────────────
  static const Color syntaxKeyDark     = Color(0xFF82B1FF); // light blue
  static const Color syntaxStringDark  = Color(0xFF69F0AE); // bright green
  static const Color syntaxNumberDark  = Color(0xFFFFAB40); // amber
  static const Color syntaxBoolDark    = Color(0xFFCE93D8); // lavender
  static const Color syntaxNullDark    = Color(0xFFEF9A9A); // light red
  static const Color syntaxBracketDark = Color(0xFF4FC3F7); // sky blue
  static const Color syntaxCommaDark   = Color(0xFF90A4AE); // blue-grey

  // ── Storage paths ────────────────────────────────────────────────────────
  static const String baseUrl            = "https://pdf-studio-pdf-craft-api.onrender.com/api/v1";
  static const String processedDirPath   = "storage/emulated/0/jedi";
  static const String rootStoragePath    = "storage/emulated/0";
  static const String downloadsStoragePath = '${Constants.rootStoragePath}/Download';
  static const String documentsStoragePath = '${Constants.rootStoragePath}/Documents';

  // ── File icons ───────────────────────────────────────────────────────────
  static const fileIcons = {
    'folder': 'assets/file-types/folder.webp',
    'json': 'assets/file-types/json.webp',
  };

  static const Map<String, String> extrnalOpenSupportedFiles = {
    ".3gp": "video/3gpp",
    ".torrent": "application/x-bittorrent",
    ".kml": "application/vnd.google-earth.kml+xml",
    ".gpx": "application/gpx+xml",
    ".csv": "application/vnd.ms-excel",
    ".apk": "application/vnd.android.package-archive",
    ".asf": "video/x-ms-asf",
    ".avi": "video/x-msvideo",
    ".bin": "application/octet-stream",
    ".bmp": "image/bmp",
    ".c": "text/plain",
    ".class": "application/octet-stream",
    ".conf": "text/plain",
    ".cpp": "text/plain",
    ".doc": "application/msword",
    ".docx": "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
    ".xls": "application/vnd.ms-excel",
    ".xlsx": "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
    ".exe": "application/octet-stream",
    ".gif": "image/gif",
    ".gtar": "application/x-gtar",
    ".gz": "application/x-gzip",
    ".h": "text/plain",
    ".htm": "text/html",
    ".html": "text/html",
    ".jar": "application/java-archive",
    ".json": "application/json",
    ".java": "text/plain",
    ".jpeg": "image/jpeg",
    ".jpg": "image/jpeg",
    ".js": "application/x-javascript",
    ".log": "text/plain",
    ".m3u": "audio/x-mpegurl",
    ".m4a": "audio/mp4a-latm",
    ".m4b": "audio/mp4a-latm",
    ".m4p": "audio/mp4a-latm",
    ".m4u": "video/vnd.mpegurl",
    ".m4v": "video/x-m4v",
    ".mov": "video/quicktime",
    ".mp2": "audio/x-mpeg",
    ".mp3": "audio/x-mpeg",
    ".mp4": "video/mp4",
    ".mpc": "application/vnd.mpohun.certificate",
    ".mpe": "video/mpeg",
    ".mpeg": "video/mpeg",
    ".mpg": "video/mpeg",
    ".mpg4": "video/mp4",
    ".mpga": "audio/mpeg",
    ".msg": "application/vnd.ms-outlook",
    ".ogg": "audio/ogg",
    ".pdf": "application/pdf",
    ".png": "image/png",
    ".pps": "application/vnd.ms-powerpoint",
    ".ppt": "application/vnd.ms-powerpoint",
    ".pptx": "application/vnd.openxmlformats-officedocument.presentationml.presentation",
    ".prop": "text/plain",
    ".rc": "text/plain",
    ".rmvb": "audio/x-pn-realaudio",
    ".rtf": "application/rtf",
    ".sh": "text/plain",
    ".tar": "application/x-tar",
    ".tgz": "application/x-compressed",
    ".txt": "text/plain",
    ".wav": "audio/x-wav",
    ".wma": "audio/x-ms-wma",
    ".wmv": "audio/x-ms-wmv",
    ".wps": "application/vnd.ms-works",
    ".xml": "text/plain",
    ".z": "application/x-compress",
    ".zip": "application/x-zip-compressed",
  };

  static bool isHiddenFileOrDir(String path) {
    return path.split('/').any((segment) => segment.startsWith('.'));
  }

  // ── Theme helpers ────────────────────────────────────────────────────────
  /// Returns the appropriate syntax colour based on current brightness.
  static Color syntaxKey(Brightness b)     => b == Brightness.dark ? syntaxKeyDark     : syntaxKeyLight;
  static Color syntaxString(Brightness b)  => b == Brightness.dark ? syntaxStringDark  : syntaxStringLight;
  static Color syntaxNumber(Brightness b)  => b == Brightness.dark ? syntaxNumberDark  : syntaxNumberLight;
  static Color syntaxBool(Brightness b)    => b == Brightness.dark ? syntaxBoolDark    : syntaxBoolLight;
  static Color syntaxNull(Brightness b)    => b == Brightness.dark ? syntaxNullDark    : syntaxNullLight;
  static Color syntaxBracket(Brightness b) => b == Brightness.dark ? syntaxBracketDark : syntaxBracketLight;
  static Color syntaxComma(Brightness b)   => b == Brightness.dark ? syntaxCommaDark   : syntaxCommaLight;
}
