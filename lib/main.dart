import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:permission_handler/permission_handler.dart';

void main() => runApp(const MaterialApp(debugShowCheckedModeBanner: false, home: SmartTvVoiceRemote()));

class SmartTvVoiceRemote extends StatefulWidget {
  const SmartTvVoiceRemote({super.key});
  @override
  State<SmartTvVoiceRemote> createState() => _SmartTvVoiceRemoteState();
}

class _SmartTvVoiceRemoteState extends State<SmartTvVoiceRemote> {
  final TextEditingController _ipController = TextEditingController(text: "192.168.1.15");
  final stt.SpeechToText _speech = stt.SpeechToText();
  bool _isListening = false;
  bool _isConnected = false;
  String _statusMessage = "أدخل IP التيفي بوكس واضغط اتصال";
  String _spokenText = "اضغط على الميكروفون وتحدث...";

  Future<void> _sendAdbCommand(String command) async {
    String ip = _ipController.text.trim();
    setState(() => _statusMessage = "جاري الاتصال بـ $ip...");
    try {
      Socket socket = await Socket.connect(ip, 5555, timeout: const Duration(seconds: 3));
      List<int> hostId = utf8.encode("host::\x00");
      socket.add(_buildAdbPacket(0x4e584e43, 0x01000000, 4096, hostId));
      await Future.delayed(const Duration(milliseconds: 250));

      List<int> shellCmd = utf8.encode("shell:$command\x00");
      socket.add(_buildAdbPacket(0x4e45504f, 1, 0, shellCmd));
      await Future.delayed(const Duration(milliseconds: 250));

      await socket.close();
      setState(() {
        _isConnected = true;
        _statusMessage = "تم الإرسال بنجاح ✓";
      });
    } catch (e) {
      setState(() {
        _isConnected = false;
        _statusMessage = "فشل الاتصال: تأكد من تفعيل ADB والـ IP";
      });
    }
  }

  Uint8List _buildAdbPacket(int cmd, int arg0, int arg1, List<int> data) {
    int checksum = data.fold(0, (prev, element) => (prev + element) & 0xFFFFFFFF);
    int magic = cmd ^ 0xFFFFFFFF;
    ByteData header = ByteData(24);
    header.setUint32(0, cmd, Endian.little);
    header.setUint32(4, arg0, Endian.little);
    header.setUint32(8, arg1, Endian.little);
    header.setUint32(12, data.length, Endian.little);
    header.setUint32(16, checksum, Endian.little);
    header.setUint32(20, magic, Endian.little);
    return Uint8List.fromList([...header.buffer.asUint8List(), ...data]);
  }

  void _processVoiceCommand(String text) {
    String cmd = text.trim();
    if (cmd.contains("شغل") || cmd.contains("اشعل") || cmd.contains("افتح التلفاز")) _sendAdbCommand("input keyevent 224");
    else if (cmd.contains("اطفئ") || cmd.contains("اغلق") || cmd.contains("طفي")) _sendAdbCommand("input keyevent 223");
    else if (cmd.contains("ارفع الصوت") || cmd.contains("علي الصوت")) _sendAdbCommand("input keyevent 24");
    else if (cmd.contains("اخفض الصوت") || cmd.contains("نقص الصوت")) _sendAdbCommand("input keyevent 25");
    else if (cmd.contains("اكتم") || cmd.contains("صامت")) _sendAdbCommand("input keyevent 164");
    else if (cmd.contains("الرئيسية") || cmd.contains("القائمة")) _sendAdbCommand("input keyevent 3");
    else if (cmd.contains("رجوع") || cmd.contains("ارجع")) _sendAdbCommand("input keyevent 4");
    else if (cmd.contains("موافق") || cmd.contains("ادخل")) _sendAdbCommand("input keyevent 23");
    else if (cmd.contains("يوتيوب")) _sendAdbCommand("monkey -p com.google.android.youtube.tv -c android.intent.category.LAUNCHER 1");
    else if (cmd.contains("نتفليكس")) _sendAdbCommand("monkey -p com.netflix.ninja -c android.intent.category.LAUNCHER 1");
    else setState(() => _statusMessage = "أمر غير معروف: $cmd");
  }

  Future<void> _toggleListening() async {
    var status = await Permission.microphone.request();
    if (!status.isGranted) return;
    if (!_isListening) {
      if (await _speech.initialize()) {
        setState(() => _isListening = true);
        _speech.listen(
          localeId: "ar_SA",
          onResult: (val) {
            setState(() => _spokenText = val.recognizedWords);
            if (val.finalResult) {
              setState(() => _isListening = false);
              _processVoiceCommand(_spokenText);
            }
          },
        );
      }
    } else {
      setState(() => _isListening = false);
      _speech.stop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      appBar: AppBar(title: const Text("الريموت الصوتي الذكي"), backgroundColor: Colors.black, centerTitle: true),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _ipController,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: "IP التيفي بوكس", labelStyle: TextStyle(color: Colors.white70), border: OutlineInputBorder()),
                  ),
                ),
                const SizedBox(width: 10),
                ElevatedButton(
                  onPressed: () => _sendAdbCommand("echo ok"),
                  style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 20)),
                  child: const Text("اتصال"),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(_statusMessage, style: TextStyle(color: _isConnected ? Colors.greenAccent : Colors.amber)),
            const Divider(color: Colors.white24, height: 30),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                ElevatedButton.icon(
                  onPressed: () => _sendAdbCommand("input keyevent 224"),
                  icon: const Icon(Icons.power_settings_new, color: Colors.white),
                  label: const Text("إشعال الكل", style: TextStyle(color: Colors.white)),
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.green[700], padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12)),
                ),
                ElevatedButton.icon(
                  onPressed: () => _sendAdbCommand("input keyevent 223"),
                  icon: const Icon(Icons.power_off, color: Colors.white),
                  label: const Text("إغلاق الكل", style: TextStyle(color: Colors.white)),
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.red[800], padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12)),
                ),
              ],
            ),
            const SizedBox(height: 25),
            Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(12)),
              child: Column(
                children: [
                  Text(_spokenText, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 16)),
                  const SizedBox(height: 15),
                  GestureDetector(
                    onTap: _toggleListening,
                    child: CircleAvatar(
                      radius: 35,
                      backgroundColor: _isListening ? Colors.red : Colors.blueAccent,
                      child: Icon(_isListening ? Icons.mic : Icons.mic_none, color: Colors.white, size: 35),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 25),
            IconButton(icon: const Icon(Icons.keyboard_arrow_up, size: 48, color: Colors.white), onPressed: () => _sendAdbCommand("input keyevent 19")),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(icon: const Icon(Icons.keyboard_arrow_left, size: 48, color: Colors.white), onPressed: () => _sendAdbCommand("input keyevent 21")),
                const SizedBox(width: 20),
                ElevatedButton(onPressed: () => _sendAdbCommand("input keyevent 23"), style: ElevatedButton.styleFrom(shape: const CircleBorder(), padding: const EdgeInsets.all(22)), child: const Text("OK")),
                const SizedBox(width: 20),
                IconButton(icon: const Icon(Icons.keyboard_arrow_right, size: 48, color: Colors.white), onPressed: () => _sendAdbCommand("input keyevent 22")),
              ],
            ),
            IconButton(icon: const Icon(Icons.keyboard_arrow_down, size: 48, color: Colors.white), onPressed: () => _sendAdbCommand("input keyevent 20")),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                IconButton(icon: const Icon(Icons.arrow_back, color: Colors.white, size: 30), onPressed: () => _sendAdbCommand("input keyevent 4")),
                IconButton(icon: const Icon(Icons.home, color: Colors.white, size: 30), onPressed: () => _sendAdbCommand("input keyevent 3")),
                IconButton(icon: const Icon(Icons.volume_down, color: Colors.white, size: 30), onPressed: () => _sendAdbCommand("input keyevent 25")),
                IconButton(icon: const Icon(Icons.volume_up, color: Colors.white, size: 30), onPressed: () => _sendAdbCommand("input keyevent 24")),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
