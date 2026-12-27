sealed class WatchedState {
  const WatchedState();
}

final class Played extends WatchedState {
  const Played();
}

final class Unplayed extends WatchedState {
  const Unplayed();
}

final class PartiallyPlayed extends WatchedState {
  final String label;

  const PartiallyPlayed(this.label);
}

/// videoaulas.online: quantas aulas do modulo faltam assistir ("falta 1", "faltam 12").
WatchedState faltamAulas(int quantas) => switch (quantas) {
      <= 0 => const Unplayed(),
      1 => const PartiallyPlayed('falta 1'),
      _ => PartiallyPlayed('faltam $quantas'),
    };
