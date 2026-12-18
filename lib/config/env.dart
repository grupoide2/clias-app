import 'package:package_info_plus/package_info_plus.dart';

class AppConfig {
  static const bool isDevelopment = false; // CAMBIA A FALSE si es producción
  static const bool usingEmulator = false; // CAMBIA A FALSE si usas dispositivo real

  // Celular por cable: antes de correr la app ejecuta `adb reverse tcp:9001 tcp:9001`
  static const bool usingAdbReverse = true;

  static String get baseUrl {
    if (isDevelopment) {
      if (usingEmulator) return "http://10.0.2.2:9001"; // Emulador
      return usingAdbReverse
          ? "http://127.0.0.1:9001" // Dispositivo real por cable (adb reverse)
          : "http://10.24.163.121:9001"; // Dispositivo real por Wi-Fi (reemplaza con tu IP local)
    } else {
      return "https://clias.ucuenca.edu.ec"; // Producción
    }
  }

  static String _appVersion = "desconocida";

  // Tomado de `version:` en pubspec.yaml (sin build number)
  static String get appVersion => _appVersion;

  static Future<void> init() async {
    final info = await PackageInfo.fromPlatform();
    _appVersion = info.version;
  }
}
