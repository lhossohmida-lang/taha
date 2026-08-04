import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/models/reservation_model.dart';
import '../../data/reservation_repository.dart';

final reservationsProvider = StreamProvider<List<Reservation>>((ref) {
  final repository = ref.watch(reservationRepositoryProvider);
  return repository.watchReservations();
});
