import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'features/online/presentation/online_audio_page.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(SmartShuffleApp(onlineAudioBuilder: (_) => const OnlineAudioPage()));
}
