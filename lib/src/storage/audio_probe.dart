import 'package:http/http.dart' as http;

/// A recording row can outlive its file: a save from before 1.0.41 kept the row
/// even when the upload never finished, so the recording sits in the list with
/// nothing behind it. Asking the storage for the first byte is the cheapest way
/// to tell a playable recording from one whose audio never arrived — a missing
/// object answers 404, and anything else (a network failure included) is not a
/// verdict that the file is gone.
Future<bool> audioMissingAt(String url) async {
  try {
    final response = await http.get(
      Uri.parse(url),
      headers: const {'Range': 'bytes=0-0'},
    );
    return response.statusCode == 404;
  } catch (_) {
    return false;
  }
}
