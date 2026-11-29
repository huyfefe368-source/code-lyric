import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:share_plus/share_plus.dart';

import 'export_service.dart';
import 'lyric_painter.dart';
import 'lyrics_to_code.dart';
import 'models.dart';
import 'templates.dart';
import 'whisper_service.dart';

void main() {
  runApp(const CodeLyricsApp());
}

class CodeLyricsApp extends StatelessWidget {
  const CodeLyricsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Code Lyrics',
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: Colors.black,
        colorScheme: const ColorScheme.dark(primary: Color(0xFFFF9E64)),
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final AudioPlayer _player = AudioPlayer();
  final WhisperService _whisper = WhisperService();
  final ExportService _exporter = ExportService();
  final TextEditingController _lyricsController = TextEditingController();

  String? _audioPath;
  String? _audioName;
  Duration _duration = Duration.zero;
  Duration _position = Duration.zero;
  bool _isPlaying = false;
  bool _busy = false;
  String _status = 'Chọn file nhạc để bắt đầu.';
  List<LyricLine> _lyricLines = const [];
  List<CodeLine> _codeLines = const [];
  LyricTemplate _template = LyricTemplate.all.first;
  int _lastUiMs = -100;
  int _exportWidth = 720;
  int _exportHeight = 1280;
  double _exportProgress = 0;
  String? _outputPath;
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<PlayerState>? _stateSub;

  @override
  void initState() {
    super.initState();
    _posSub = _player.positionStream.listen((pos) {
      // Giới hạn cập nhật UI ở ~30fps để xem trước mượt mà không tốn pin.
      if (!mounted) return;
      if ((pos.inMilliseconds - _lastUiMs).abs() < 33 && _isPlaying) return;
      _lastUiMs = pos.inMilliseconds;
      setState(() => _position = pos);
    });
    _stateSub = _player.playerStateStream.listen((state) {
      if (mounted) setState(() => _isPlaying = state.playing);
    });
  }

  @override
  void dispose() {
    _posSub?.cancel();
    _stateSub?.cancel();
    _player.dispose();
    _lyricsController.dispose();
    _whisper.releaseModel();
    super.dispose();
  }

  Future<void> _pickAudio() async {
    final file = await FilePicker.pickFile(type: FileType.audio);
    if (file == null || file.path == null) return;
    setState(() {
      _audioPath = file.path;
      _audioName = file.name;
      _status = 'Đã chọn nhạc. Bấm Nhận diện lyrics hoặc dán lyrics tay.';
      _outputPath = null;
    });
    final dur = await _player.setFilePath(file.path!);
    if (mounted && dur != null) {
      setState(() => _duration = dur);
    }
  }

  Future<void> _runWhisper() async {
    if (_audioPath == null) return;
    setState(() {
      _busy = true;
      _status = 'Đang nhận diện lyrics trên máy (lần đầu cần mạng tải model)...';
    });
    try {
      final lines = await _whisper.transcribeFile(
        _audioPath!,
        onProgress: (percent) {
          if (mounted) {
            setState(() => _status = 'Đang nhận diện lyrics... $percent%');
          }
        },
      );
      if (lines.isEmpty) {
        setState(() => _status =
            'Không nghe được lyrics. Hãy dán lyrics tay ở ô bên dưới rồi bấm Tạo code.');
        return;
      }
      _lyricsController.text = lines.map((l) => l.text).join('\n');
      setState(() {
        _lyricLines = lines;
        _codeLines = lyricsToCodeLines(lines);
        _status = 'Nhận diện xong ${lines.length} dòng. Kiểm tra và sửa nếu sai.';
      });
    } catch (e) {
      setState(() => _status = 'Nhận diện lỗi: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _buildCodeFromManual() {
    if (_duration <= Duration.zero) {
      setState(() => _status = 'Chưa có thời lượng nhạc. Chọn lại file nhạc.');
      return;
    }
    final lines = alignManualLyrics(_lyricsController.text, _duration);
    if (lines.isEmpty) {
      setState(() => _status = 'Ô lyrics đang trống.');
      return;
    }
    setState(() {
      _lyricLines = lines;
      _codeLines = lyricsToCodeLines(lines);
      _status = 'Đã tạo ${lines.length} dòng từ lyrics tay (chia đều theo thời gian).';
    });
  }

  void _editCodeLine(int index, String newCode) {
    setState(() {
      final updated = List<CodeLine>.of(_codeLines);
      updated[index] = retokenize(updated[index], newCode);
      _codeLines = updated;
    });
  }

  Future<void> _togglePlay() async {
    if (_audioPath == null) return;
    if (_isPlaying) {
      await _player.pause();
    } else {
      if (_position >= _duration && _duration > Duration.zero) {
        await _player.seek(Duration.zero);
      }
      await _player.play();
    }
  }

  Future<void> _export() async {
    if (_audioPath == null || _codeLines.isEmpty) return;
    setState(() {
      _busy = true;
      _exportProgress = 0;
      _status = 'Đang export video...';
      _outputPath = null;
    });
    try {
      final path = await _exporter.exportVideo(
        ExportConfig(
          width: _exportWidth,
          height: _exportHeight,
          fps: 30,
          audioPath: _audioPath!,
          lyricLines: _lyricLines,
          codeLines: _codeLines,
          template: _template,
          duration: _duration,
        ),
        onProgress: (progress, stage) {
          if (mounted) {
            setState(() {
              _exportProgress = progress;
              _status = '$stage ${(progress * 100).round()}%';
            });
          }
        },
      );
      setState(() {
        _outputPath = path;
        _status = 'Export xong: $path';
      });
    } catch (e) {
      setState(() => _status = 'Export lỗi: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Code Lyrics')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          FilledButton.icon(
            onPressed: _busy ? null : _pickAudio,
            icon: const Icon(Icons.audio_file),
            label: Text(_audioName ?? 'Chọn file nhạc'),
          ),
          if (_audioName != null) ...[
            const SizedBox(height: 8),
            Text(
              'Thời lượng: ${_duration.inSeconds}s • ${_audioName!}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: (_busy || _audioPath == null) ? null : _runWhisper,
                  icon: const Icon(Icons.mic),
                  label: const Text('Nhận diện lyrics'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : _buildCodeFromManual,
                  icon: const Icon(Icons.code),
                  label: const Text('Tạo code'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _lyricsController,
            minLines: 4,
            maxLines: 8,
            decoration: const InputDecoration(
              labelText: 'Lyrics (mỗi dòng một câu hát)',
              border: OutlineInputBorder(),
              hintText: 'Dán lyrics vào đây nếu không dùng nhận diện tự động',
            ),
          ),
          const SizedBox(height: 16),
          const Text('Xem trước', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Center(
            child: AspectRatio(
              aspectRatio: 9 / 16,
              child: Container(
                constraints: const BoxConstraints(maxHeight: 520),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.white24),
                  borderRadius: BorderRadius.circular(12),
                ),
                clipBehavior: Clip.antiAlias,
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: LyricFramePainter(
                      lyricLines: _lyricLines,
                      codeLines: _codeLines,
                      time: _position,
                      template: _template,
                    ),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              IconButton.filled(
                onPressed: _audioPath == null ? null : _togglePlay,
                icon: Icon(_isPlaying ? Icons.pause : Icons.play_arrow),
                tooltip: _isPlaying ? 'Tạm dừng' : 'Phát thử',
              ),
              Expanded(
                child: Slider(
                  value: _duration.inMilliseconds == 0
                      ? 0
                      : (_position.inMilliseconds / _duration.inMilliseconds)
                          .clamp(0.0, 1.0),
                  onChanged: _duration.inMilliseconds == 0
                      ? null
                      : (v) => _player.seek(Duration(
                          milliseconds:
                              (v * _duration.inMilliseconds).round())),
                ),
              ),
              Text(
                  '${_position.inSeconds}s / ${_duration.inSeconds}s'),
            ],
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<LyricTemplate>(
            initialValue: _template,
            decoration: const InputDecoration(
              labelText: 'Mẫu video lyric',
              border: OutlineInputBorder(),
            ),
            items: LyricTemplate.all
                .map((p) => DropdownMenuItem(value: p, child: Text(p.nameVi)))
                .toList(),
            onChanged: (p) {
              if (p != null) setState(() => _template = p);
            },
          ),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: '720', label: Text('720x1280')),
              ButtonSegment(value: '1080', label: Text('1080x1920')),
            ],
            selected: {_exportWidth == 720 ? '720' : '1080'},
            onSelectionChanged: (s) {
              setState(() {
                if (s.first == '720') {
                  _exportWidth = 720;
                  _exportHeight = 1280;
                } else {
                  _exportWidth = 1080;
                  _exportHeight = 1920;
                }
              });
            },
          ),
          const SizedBox(height: 16),
          if (_codeLines.isNotEmpty) ...[
            const Text('Code (sửa tay từng dòng)',
                style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            for (var i = 0; i < _codeLines.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TextFormField(
                  key: ValueKey('code-$i-${_codeLines[i].plainText}'),
                  initialValue: _codeLines[i].plainText,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                  decoration: InputDecoration(
                    labelText: 'Dòng ${i + 1}',
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  onFieldSubmitted: (v) => _editCodeLine(i, v),
                ),
              ),
          ],
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: (_busy || _audioPath == null || _codeLines.isEmpty)
                ? null
                : _export,
            icon: const Icon(Icons.movie_creation),
            label: const Text('Export video'),
          ),
          if (_busy) ...[
            const SizedBox(height: 8),
            LinearProgressIndicator(value: _exportProgress == 0 ? null : _exportProgress),
            TextButton(
              onPressed: () => _exporter.cancel(),
              child: const Text('Hủy export'),
            ),
          ],
          const SizedBox(height: 8),
          Text(_status),
          if (_outputPath != null) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => SharePlus.instance.share(
                ShareParams(files: [XFile(_outputPath!)]),
              ),
              icon: const Icon(Icons.share),
              label: const Text('Chia sẻ video'),
            ),
            if (Platform.isIOS)
              const Text(
                'File nằm trong thư mục Documents của app. Dùng nút Chia sẻ để lưu vào Ảnh hoặc gửi đi.',
                style: TextStyle(fontSize: 12, color: Colors.white60),
              ),
          ],
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
