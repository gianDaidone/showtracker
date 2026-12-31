// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'movies_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Se il film è in libreria, il dettaglio online ne aggiorna anche i metadati
/// salvati: è l'unico momento in cui un'uscita rinviata viene corretta.

@ProviderFor(movieDetail)
final movieDetailProvider = MovieDetailFamily._();

/// Se il film è in libreria, il dettaglio online ne aggiorna anche i metadati
/// salvati: è l'unico momento in cui un'uscita rinviata viene corretta.

final class MovieDetailProvider extends $FunctionalProvider<
        AsyncValue<TmdbMovieDetail>, TmdbMovieDetail, FutureOr<TmdbMovieDetail>>
    with $FutureModifier<TmdbMovieDetail>, $FutureProvider<TmdbMovieDetail> {
  /// Se il film è in libreria, il dettaglio online ne aggiorna anche i metadati
  /// salvati: è l'unico momento in cui un'uscita rinviata viene corretta.
  MovieDetailProvider._(
      {required MovieDetailFamily super.from, required int super.argument})
      : super(
          retry: null,
          name: r'movieDetailProvider',
          isAutoDispose: true,
          dependencies: null,
          $allTransitiveDependencies: null,
        );

  @override
  String debugGetCreateSourceHash() => _$movieDetailHash();

  @override
  String toString() {
    return r'movieDetailProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<TmdbMovieDetail> $createElement(
          $ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<TmdbMovieDetail> create(Ref ref) {
    final argument = this.argument as int;
    return movieDetail(
      ref,
      argument,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is MovieDetailProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$movieDetailHash() => r'eca531bfaa335834879abf0b7edd5a3014dc35c9';

/// Se il film è in libreria, il dettaglio online ne aggiorna anche i metadati
/// salvati: è l'unico momento in cui un'uscita rinviata viene corretta.

final class MovieDetailFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<TmdbMovieDetail>, int> {
  MovieDetailFamily._()
      : super(
          retry: null,
          name: r'movieDetailProvider',
          dependencies: null,
          $allTransitiveDependencies: null,
          isAutoDispose: true,
        );

  /// Se il film è in libreria, il dettaglio online ne aggiorna anche i metadati
  /// salvati: è l'unico momento in cui un'uscita rinviata viene corretta.

  MovieDetailProvider call(
    int tmdbId,
  ) =>
      MovieDetailProvider._(argument: tmdbId, from: this);

  @override
  String toString() => r'movieDetailProvider';
}

@ProviderFor(TrackedMoviesNotifier)
final trackedMoviesProvider = TrackedMoviesNotifierProvider._();

final class TrackedMoviesNotifierProvider
    extends $StreamNotifierProvider<TrackedMoviesNotifier, List<TrackedMovy>> {
  TrackedMoviesNotifierProvider._()
      : super(
          from: null,
          argument: null,
          retry: null,
          name: r'trackedMoviesProvider',
          isAutoDispose: false,
          dependencies: null,
          $allTransitiveDependencies: null,
        );

  @override
  String debugGetCreateSourceHash() => _$trackedMoviesNotifierHash();

  @$internal
  @override
  TrackedMoviesNotifier create() => TrackedMoviesNotifier();
}

String _$trackedMoviesNotifierHash() =>
    r'ac64976269de46e85b1bc994662cd23f94eaaafc';

abstract class _$TrackedMoviesNotifier
    extends $StreamNotifier<List<TrackedMovy>> {
  Stream<List<TrackedMovy>> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref as $Ref<AsyncValue<List<TrackedMovy>>, List<TrackedMovy>>;
    final element = ref.element as $ClassProviderElement<
        AnyNotifier<AsyncValue<List<TrackedMovy>>, List<TrackedMovy>>,
        AsyncValue<List<TrackedMovy>>,
        Object?,
        Object?>;
    return element.handleCreate(ref, build);
  }
}

@ProviderFor(upcomingMovies)
final upcomingMoviesProvider = UpcomingMoviesProvider._();

final class UpcomingMoviesProvider extends $FunctionalProvider<
        AsyncValue<List<TrackedMovy>>,
        List<TrackedMovy>,
        Stream<List<TrackedMovy>>>
    with
        $FutureModifier<List<TrackedMovy>>,
        $StreamProvider<List<TrackedMovy>> {
  UpcomingMoviesProvider._()
      : super(
          from: null,
          argument: null,
          retry: null,
          name: r'upcomingMoviesProvider',
          isAutoDispose: true,
          dependencies: null,
          $allTransitiveDependencies: null,
        );

  @override
  String debugGetCreateSourceHash() => _$upcomingMoviesHash();

  @$internal
  @override
  $StreamProviderElement<List<TrackedMovy>> $createElement(
          $ProviderPointer pointer) =>
      $StreamProviderElement(pointer);

  @override
  Stream<List<TrackedMovy>> create(Ref ref) {
    return upcomingMovies(ref);
  }
}

String _$upcomingMoviesHash() => r'c5101e249beb2ba37870569de27d478e2c5ff6db';
