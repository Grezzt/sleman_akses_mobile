import 'package:hive_flutter/hive_flutter.dart';
import 'package:uuid/uuid.dart';

class CrdtStamp {
  const CrdtStamp({required this.clock, required this.nodeId});

  final int clock;
  final String nodeId;
}

/// Lamport logical clock + node id stabil untuk LWW-Register dan idempotensi
/// operasi offline-first lintas perangkat.
class CrdtClockService {
  CrdtClockService._internal();
  static final CrdtClockService _instance = CrdtClockService._internal();
  factory CrdtClockService() => _instance;

  static const String _boxName = 'crdt_meta_box';

  Future<Box> _box() async {
    if (Hive.isBoxOpen(_boxName)) {
      return Hive.box(_boxName);
    }
    return Hive.openBox(_boxName);
  }

  Future<String> nodeId() async {
    final box = await _box();
    final existing = box.get('node_id')?.toString() ?? '';
    if (existing.isNotEmpty) return existing;

    final id = const Uuid().v4();
    await box.put('node_id', id);
    return id;
  }

  Future<CrdtStamp> tick() async {
    final box = await _box();
    final current = (box.get('clock') as num?)?.toInt() ?? 0;
    final next = current + 1;
    await box.put('clock', next);
    return CrdtStamp(clock: next, nodeId: await nodeId());
  }

  Future<void> observe(int remoteClock) async {
    final box = await _box();
    final current = (box.get('clock') as num?)?.toInt() ?? 0;
    if (remoteClock > current) {
      await box.put('clock', remoteClock);
    }
  }
}
