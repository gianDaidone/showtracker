import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Cresce a ogni ritorno dell'app in primo piano.
///
/// Le liste che confrontano una data con «adesso» la osservano: il passare del
/// tempo non modifica il DB, quindi nessuno stream le farebbe ricalcolare.
final foregroundRevisionProvider =
    NotifierProvider<ForegroundRevision, int>(ForegroundRevision.new);

class ForegroundRevision extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}
