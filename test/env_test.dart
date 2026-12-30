import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:overstock_app/session/session.dart';

void main() {
  test('the server comes from the .env built into the app', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await dotenv.load();
    expect(apiUrl, dotenv.env['API_URL']);
    expect(Uri.parse(apiUrl).origin, apiUrl, reason: 'API_URL has no path and no final slash');
  });
}
