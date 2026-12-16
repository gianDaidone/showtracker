# third_party

## home_widget

Copia di [`home_widget`](https://pub.dev/packages/home_widget) **0.10.0**, usata
tramite `dependency_overrides` in `pubspec.yaml`. Differenze rispetto al pacchetto
pubblicato:

- `android/build.gradle`: `apply plugin: 'kotlin-android'` diventa
  `pluginManager.apply('kotlin-android')`. Il comportamento è identico (il plugin
  viene applicato solo se `android.builtInKotlin` è disattivato), ma Flutter
  cerca la forma `apply plugin:` con una regex e, non vedendo l'`if` intorno,
  stampava a ogni build "Your app uses the following plugins that apply Kotlin
  Gradle Plugin (KGP): home_widget".
- `pubspec.yaml`: tolti `resolution: workspace` (il pacchetto upstream vive in un
  workspace pub) e `screenshots`; copiati solo `lib/`, `android/`, `ios/`.

Segnalazione upstream: https://github.com/ABausG/home_widget/issues/461 (chiusa
come duplicato, nessuna correzione al 2026-10-07).

**Quando una nuova versione di home_widget non usa più `apply plugin:
'kotlin-android'`, cancella questa cartella e il blocco `dependency_overrides`.**

## flutter_local_notifications

Copia di [`flutter_local_notifications`](https://pub.dev/packages/flutter_local_notifications)
**21.0.0**, usata tramite `dependency_overrides` in `pubspec.yaml`; copiati solo
`lib/`, `android/`, `ios/`, `macos/`, `pubspec.yaml` e `LICENSE`. Differenze:

- nuovo `android/.../NotificationDecorator.java`: interfaccia che restituisce le
  viste {compressa, espansa} di una notifica, oppure null;
- `FlutterLocalNotificationsPlugin.java`: campo statico `notificationDecorator`
  e `applyDecorator`, chiamato subito prima di `builder.build()`. Con viste
  valide imposta `DecoratedCustomViewStyle`, le due viste e toglie la
  `largeIcon`; se il decoratore lancia un'eccezione resta il modello standard.

Il plugin non supporta layout personalizzati, e il modello standard di Android
mette la `largeIcon` in alto a destra come piccolo quadrato. L'app registra
`EpisodeNotificationDecorator` in `ShowTrackerApplication`, prima di ogni
receiver, per avere la locandina verticale centrata e il testo in grassetto.
Pianificazione, riavvio e persistenza restano quelli del plugin.

**Per aggiornare il plugin: riportare le due modifiche sulla nuova versione
(cercare «ShowTracker patch»), oppure rimuovere la cartella, l'override e il
decoratore se upstream aggiunge layout personalizzati.**
