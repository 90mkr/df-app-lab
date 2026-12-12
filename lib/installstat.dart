part of 'main.dart';

// ---------------- 설치·이용 집계 (대표님 12-12: 니즈콕과 똑같이) ----------------
// 첫 실행 = 설치 1건(kp_installs), 하루 첫 실행 = 이용자 1명(kp_opens), 화면을 열면 = 기능 사용(kp_uses, 하루 한 번).
// 개인정보 없음 — 기기마다 뜻 없는 임의 번호 하나만 쓴다. 실패해도 앱은 그대로.
// 보는 곳: 앱 관리자 화면 「설치 통계」 칸, 자세히는 90mkr.github.io/df-app-lab/stats.html

const _kpDev = 'kp_dev';
const _kpOpenDay = 'kp_open_day';
// 앱 판 번호 — 출시할 때 pubspec.yaml 의 version 과 같이 바꾼다
const kpVer = '0.1.0';
const kStatsUrl = 'https://90mkr.github.io/df-app-lab/stats.html';

String _kpRid() {
  const c = 'abcdefghijkmnpqrstuvwxyz23456789';
  final r = math.Random.secure();
  return List.generate(20, (_) => c[r.nextInt(c.length)]).join();
}

String kpDay(DateTime d) => '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';

String _kpRef = '';

Future<String> _kpSource() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return '';
  try {
    final d = await PlayInstallReferrer.installReferrer;
    final raw = d.installReferrer ?? '';
    _kpRef = raw.length > 200 ? raw.substring(0, 200) : raw;
    // 구글 광고로 온 설치는 utm_source 대신 gclid 꼬리표가 붙어 옴
    if (raw.contains('gclid') || raw.contains('utm_medium=cpc') || raw.contains('adwords')) return 'google-ads';
    final m = RegExp(r'utm_source=([^&]+)').firstMatch(raw);
    final s = m == null ? '' : Uri.decodeComponent(m.group(1)!);
    return s.length > 40 ? s.substring(0, 40) : s;
  } catch (_) {
    return '';
  }
}

/// 앱이 아무것도 저장하기 전에 본 「이미 저장값이 있었나」 — main 맨 앞에서 잡는다 (업데이트로 넘어온 기존 사용자 구분)
bool _kpHadPrefs = false;

Future<void> snapLaunch() async {
  if (kIsWeb) return;
  try {
    final p = await SharedPreferences.getInstance();
    _kpHadPrefs = p.getKeys().isNotEmpty;
  } catch (_) {}
}

/// 지금 보고 있는 동네 (「인천 연수구 송도」처럼) — 지도 화면이 채운다
String Function()? kpRegionOf;

/// main 에서 앱이 뜬 뒤 한 번 부른다 (기다리지 않음)
Future<void> logLaunch() async {
  if (kIsWeb) return;
  try {
    if (!await fbReady()) return;
    final p = await SharedPreferences.getInstance();
    final plat = defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';
    final day = kpDay(DateTime.now());

    var id = p.getString(_kpDev);
    if (id == null) {
      final upgraded = _kpHadPrefs; // 이미 다른 저장값이 있으면 업데이트로 넘어온 기존 사용자 → 새 설치 숫자에서 뺀다
      id = _kpRid();
      await p.setString(_kpDev, id);
      await fsdb.collection('kp_installs').doc(id).set({
        'at': fs.FieldValue.serverTimestamp(),
        'day': day,
        'p': plat,
        'v': kpVer,
        'src': upgraded ? '' : await _kpSource(),
        'ref': upgraded ? '' : _kpRef,
        'up': upgraded,
      });
    }

    if (p.getString(_kpOpenDay) != day) {
      // 어느 동네를 보는 사람인지 — 동네 자료를 불러올 때까지 잠깐 기다림
      var sd = '';
      for (var i = 0; i < 12; i++) {
        sd = (kpRegionOf?.call() ?? '').trim();
        if (sd.isNotEmpty) break;
        await Future.delayed(const Duration(milliseconds: 500));
      }
      await fsdb.collection('kp_opens').doc('${day}_$id').set({
        'at': fs.FieldValue.serverTimestamp(),
        'day': day,
        'p': plat,
        'v': kpVer,
        'sd': sd.length > 20 ? sd.substring(0, 20) : sd,
      });
      await p.setString(_kpOpenDay, day);
    }
  } catch (_) {}
}

/// 기능(화면)을 열 때 — 한 기기·한 기능·하루 한 건
final _kpUsedToday = <String>{};
Future<void> logUse(String fid) async {
  if (kIsWeb) return;
  try {
    final day = kpDay(DateTime.now());
    if (!_kpUsedToday.add('${day}_$fid')) return;
    if (!await fbReady()) return;
    final p = await SharedPreferences.getInstance();
    final id = p.getString(_kpDev);
    if (id == null) return;
    final f = fid.length > 20 ? fid.substring(0, 20) : fid;
    await fsdb.collection('kp_uses').doc('${day}_${id}_$f').set({
      'at': fs.FieldValue.serverTimestamp(),
      'day': day,
      'f': f,
    });
  } catch (_) {}
}

// ---------------- 관리자 화면 「설치 통계」 칸 ----------------
class StatsAdminTab extends StatefulWidget {
  const StatsAdminTab({super.key});
  @override
  State<StatsAdminTab> createState() => _StatsAdminTabState();
}

class _StatsAdminTabState extends State<StatsAdminTab> {
  final List<StreamSubscription> _subs = [];
  List<Map<String, dynamic>> today = [];
  int opens = 0;
  int? total;
  String? err;
  late String day;

  static const src = {'google-ads': '구글 광고', 'youtube': '유튜브', 'instagram': '인스타그램', 'google-play': '스토어 검색'};

  @override
  void initState() {
    super.initState();
    day = kpDay(DateTime.now());
    _listen();
  }

  void _listen() {
    _subs.add(fsdb.collection('kp_installs').where('day', isEqualTo: day).snapshots().listen((s) {
      final rows = s.docs.map((d) => d.data()).where((r) => r['up'] != true && r['at'] is fs.Timestamp).toList()
        ..sort((a, b) => (b['at'] as fs.Timestamp).compareTo(a['at'] as fs.Timestamp));
      if (mounted) setState(() => today = rows);
      _count();
    }, onError: (e) {
      if (mounted) setState(() => err = '통계를 볼 권한이 없어요 (파이어베이스 규칙 확인)');
    }));
    _subs.add(fsdb.collection('kp_opens').where('day', isEqualTo: day).snapshots().listen((s) {
      if (mounted) setState(() => opens = s.size);
    }, onError: (_) {}));
  }

  Future<void> _count() async {
    try {
      final c = await fsdb.collection('kp_installs').where('up', isEqualTo: false).count().get();
      if (mounted) setState(() => total = c.count);
    } catch (_) {}
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  String _hm(fs.Timestamp t) {
    final d = t.toDate();
    return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  String _src(Map<String, dynamic> r) {
    final s = '${r['src'] ?? ''}';
    if (s == 'google-ads') return '구글 광고';
    return src[s] == null ? '광고 외' : '광고 외 · ${src[s]}';
  }

  Widget _num(String label, String v, {bool main = false}) => Expanded(
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            color: main ? kPoint : Colors.white,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: main ? kPoint : kPillLine),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(fontSize: 11.5, color: main ? Colors.white.withValues(alpha: 0.85) : kSub)),
            const SizedBox(height: 2),
            Text(v, style: TextStyle(fontSize: main ? 28 : 22, fontWeight: FontWeight.w800, color: main ? Colors.white : kInk, letterSpacing: -0.6, height: 1.15)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final hourAgo = DateTime.now().subtract(const Duration(hours: 1));
    final hour = today.where((r) => (r['at'] as fs.Timestamp).toDate().isAfter(hourAgo)).length;
    return ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 30), children: [
      Row(children: [
        const Text('실시간 설치 현황', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: kInk, letterSpacing: -0.3)),
        const Spacer(),
        admBtn('자세히 보기 (웹)', () => launchUrl(Uri.parse(kStatsUrl), mode: LaunchMode.externalApplication)),
      ]),
      const SizedBox(height: 10),
      if (err != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(err!, style: const TextStyle(fontSize: 12.5, color: kAccent))),
      Row(children: [
        _num('오늘 새 설치', '${today.length}', main: true),
        const SizedBox(width: 8),
        _num('최근 1시간', '$hour'),
      ]),
      const SizedBox(height: 8),
      Row(children: [
        _num('오늘 앱 연 사람', '$opens'),
        const SizedBox(width: 8),
        _num('누적 새 설치', total == null ? '-' : '$total'),
      ]),
      const SizedBox(height: 18),
      const Text('방금 들어온 설치', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: kInk)),
      const SizedBox(height: 6),
      const Divider(height: 1, color: kHair),
      if (today.isEmpty)
        const Padding(padding: EdgeInsets.symmetric(vertical: 14), child: Text('오늘은 아직 새 설치가 없어요', style: TextStyle(fontSize: 13, color: kSub)))
      else
        for (final r in today.take(40))
          Container(
            height: 36,
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: kHair))),
            child: Row(children: [
              SizedBox(width: 56, child: Text(_hm(r['at'] as fs.Timestamp), style: const TextStyle(fontSize: 13, color: kSub))),
              Expanded(child: Text(_src(r), style: TextStyle(fontSize: 13, fontWeight: r['src'] == 'google-ads' ? FontWeight.w700 : FontWeight.w500, color: kInk))),
              Text(r['p'] == 'ios' ? '아이폰' : '안드로이드', style: const TextStyle(fontSize: 12.5, color: kSub)),
              const SizedBox(width: 10),
              Text('${r['v'] ?? ''}', style: const TextStyle(fontSize: 12, color: kSub)),
            ]),
          ),
      const SizedBox(height: 14),
      const Text('· 집계가 들어간 업데이트 이후 설치부터 잡혀요. 업데이트로 넘어온 기존 사용자는 새 설치에서 뺍니다.\n· 14일 흐름·재방문율·많이 쓰는 기능·지역은 「자세히 보기 (웹)」에서 볼 수 있어요.',
          style: TextStyle(fontSize: 11.5, color: kSub, height: 1.5)),
    ]);
  }
}
