import 'data/repositories.dart';
import 'unity/mock_unity_bridge.dart';
import 'unity/unity_backend.dart';
import 'unity/unity_bridge.dart';

/// Standaard draait de app met een nep-Unity.
/// Echte Unity: flutter run --dart-define=MOCK_UNITY=false
/// (werkt pas als lib/unity/unity_backend.dart naar real_unity.dart wijst).
const bool kMockUnity = bool.fromEnvironment('MOCK_UNITY', defaultValue: true);

class Services {
  static final auth = AuthService();
  static final catalog = CatalogRepository();
  static final configurations = ConfigurationRepository();
  static final race = RaceRepository();
  static final wallet = WalletRepository();
  static final ghosts = GhostRepository();
  static final pvp = PvpRepository();
  static final settings = SettingsRepository();

  static UnityBridge createUnityBridge() =>
      (kMockUnity || !kRealUnityAvailable) ? MockUnityBridge() : createRealUnityBridge();
}
