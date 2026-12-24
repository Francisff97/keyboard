import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../brand.dart';
import '../aula/aula_state.dart';
import '../model/keyboard.dart';
import '../model/profile.dart';
import '../state.dart';
import '../widgets.dart';
import 'aula_board.dart';
import 'aula_panel.dart';
import 'key_editor.dart';
import 'keyboard_view.dart';
import 'mouse_view.dart';
import 'side_panel.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ListenableBuilder(
        listenable: Listenable.merge([state, state.aula]),
        builder: (context, _) {
          if (!state.loaded) return const SizedBox.shrink();
          // I pulsanti del mouse premuti si accendono sul mouse disegnato.
          return Listener(
            onPointerDown: (e) => state.mouseButtons(e.buttons),
            onPointerUp: (e) => state.mouseButtons(e.buttons),
            child: CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.keyS, meta: true): state.apply,
                const SingleActivator(LogicalKeyboardKey.digit1, meta: true): () => state.setLayer(0),
                const SingleActivator(LogicalKeyboardKey.digit2, meta: true): () => state.setLayer(1),
                const SingleActivator(LogicalKeyboardKey.digit3, meta: true): () => state.setLayer(2),
              },
              child: Focus(
                autofocus: true,
                child: Column(
                  children: [
                    _TopBar(state: state, onAbout: () => _showAbout(context)),
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(width: 250, child: SidePanel(state: state)),
                          Container(width: 1, color: FD.lineSoft),
                          Expanded(child: _Center(state: state)),
                          Container(width: 1, color: FD.lineSoft),
                          SizedBox(
                            width: 340,
                            child: state.inAulaPage ? AulaPanel(state: state) : KeyEditor(state: state),
                          ),
                        ],
                      ),
                    ),
                    const _Footer(),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _showAbout(BuildContext context) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.7),
      builder: (context) => Dialog(
        backgroundColor: FD.surface,
        shape: const RoundedRectangleBorder(side: BorderSide(color: FD.line)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Padding(
            padding: const EdgeInsets.all(36),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const FDLogo(height: 56),
                const SizedBox(height: 28),
                Text('TOCCO', style: FD.displayStyle(44)),
                const SizedBox(height: 8),
                Text('LA TUA TASTIERA, SU MISURA', style: FD.monoStyle(size: 10, color: FD.accent)),
                const SizedBox(height: 24),
                const Text(
                  'Cambia cosa fanno i tasti della tua tastiera meccanica: scorciatoie, testi, app, '
                  'una seconda funzione tenendo premuto e profili diversi per ogni app. '
                  'Sulla AULA F75 Max comanda anche luci, schermo e tasti nella memoria della tastiera.',
                  style: TextStyle(fontSize: 14, height: 1.6, color: FD.text),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Il protocollo della AULA F75 Max viene da Aula F75 Max Driver di Vitaly (licenza MIT). '
                  'Tocco non è un prodotto AULA o EPOMAKER.',
                  style: TextStyle(fontSize: 12, height: 1.5, color: FD.muted),
                ),
                const SizedBox(height: 8),
                Text(
                  'Le impostazioni stanno in ${state.store.path}',
                  style: const TextStyle(fontSize: 12, height: 1.5, color: FD.muted),
                ),
                const SizedBox(height: 28),
                Container(height: 1, color: FD.line),
                const SizedBox(height: 20),
                Text('FATTA DA FRANCESCO FERRI', style: FD.monoStyle(size: 10, color: FD.text)),
                const SizedBox(height: 4),
                const Text(
                  'Designer e sviluppatore web. Todi, Umbria.',
                  style: TextStyle(fontSize: 13, color: FD.muted),
                ),
                const SizedBox(height: 20),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    FDButton(label: 'francescoferri.me', onPressed: () => openLink(FDLinks.site)),
                    FDButton(label: 'Scrivimi', onPressed: () => openLink(FDLinks.email)),
                    FDButton(label: 'Chiudi', onPressed: () => Navigator.of(context).pop()),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------

class _Center extends StatelessWidget {
  const _Center({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    // Con la AULA ci sono una riga e un disegno in più: se la finestra è bassa si scorre.
    if (state.showsAula && !state.inAulaPage) {
      return LayoutBuilder(
        builder: (context, c) => SingleChildScrollView(
          child: SizedBox(height: math.max(c.maxHeight, 880), child: _content(context)),
        ),
      );
    }
    return _content(context);
  }

  Widget _content(BuildContext context) {
    final p = state.profile;
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 24, 28, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Nome del profilo e azioni.
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Text(
                  state.inAulaPage ? 'AULA F75 MAX' : p.name.toUpperCase(),
                  overflow: TextOverflow.ellipsis,
                  style: FD.displayStyle(44),
                ),
              ),
              if (!state.inAulaPage) FDTextLink(label: 'Rinomina', onTap: () => _rename(context)),
              if (!p.global && !state.inAulaPage) ...[
                const SizedBox(width: 20),
                FDTextLink(label: 'Elimina', onTap: () => _confirmDelete(context)),
              ],
            ],
          ),
          const SizedBox(height: 12),
          if (state.inAulaPage)
            Text('QUELLO CHE MANDI DA QUI RESTA NELLA TASTIERA', style: FD.monoStyle(size: 9.5))
          else
            _AppsRow(state: state, onAdd: () => _addApp(context), onAddSite: () => _addSite(context)),
          const SizedBox(height: 22),

          // Dispositivi gestiti.
          _DevicesRow(state: state),
          if (state.showsAula) ...[const SizedBox(height: 12), _AulaTabs(state: state)],
          if (state.inAulaPage)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 18),
                child: AulaCenter(state: state),
              ),
            )
          else ...[
            _InputHint(state: state),
            const SizedBox(height: 12),

            // Livelli e etichette.
            if (state.device != null)
              Row(
                children: [
                  for (var l = 0; l < layerCount; l++) ...[
                    Tooltip(
                      message: '⌘${l + 1}',
                      child: FDChip(
                        label: '${layerNames[l]}${_count(l) > 0 ? '  ${_count(l)}' : ''}',
                        selected: state.layer == l,
                        onTap: () => state.setLayer(l),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  const Spacer(),
                  if (!state.layout.isMouse) ...[
                    Text('ETICHETTE', style: FD.monoStyle(size: 9.5)),
                    const SizedBox(width: 12),
                    FDChip(label: 'US', selected: !state.italianLegends, onTap: () => state.setItalianLegends(false)),
                    const SizedBox(width: 6),
                    FDChip(label: 'ITA', selected: state.italianLegends, onTap: () => state.setItalianLegends(true)),
                  ],
                ],
              ),
            const SizedBox(height: 18),

            _EngineBanner(state: state),

            // Il dispositivo disegnato.
            if (state.device == null)
              Container(
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(border: Border.all(color: FD.line)),
                child: const Hint(
                  'Nessun dispositivo attivo. Spunta una tastiera o un mouse nella colonna a sinistra.',
                ),
              )
            else
              Container(
                padding: const EdgeInsets.fromLTRB(14, 24, 14, 10),
                decoration: BoxDecoration(border: Border.all(color: FD.line)),
                child: Column(
                  children: [
                    if (state.layout.isMouse) MouseView(state: state, maxHeight: 340) else KeyboardView(state: state),
                    const SizedBox(height: 6),
                    _Legend(mouse: state.layout.isMouse),
                  ],
                ),
              ),
            const SizedBox(height: 22),
            Expanded(child: _ChangesList(state: state)),
          ],
        ],
      ),
    );
  }

  int _count(int layer) => state.device == null ? 0 : state.profile.layer(state.device!.id, layer).length;

  Future<void> _rename(BuildContext context) async {
    final c = TextEditingController(text: state.profile.name);
    final name = await showDialog<String>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.7),
      builder: (context) => _SmallDialog(
        title: 'Rinomina',
        body: TextField(
          controller: c,
          autofocus: true,
          style: const TextStyle(fontSize: 16, color: FD.text),
          decoration: fdInput('Nome del profilo'),
          onSubmitted: (v) => Navigator.of(context).pop(v),
        ),
        actions: [FDButton(label: 'Salva', filled: true, onPressed: () => Navigator.of(context).pop(c.text))],
      ),
    );
    if (name != null) state.renameProfile(name);
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.7),
      builder: (context) => _SmallDialog(
        title: 'Elimino ${state.profile.name}?',
        body: const Text(
          'Le sue app torneranno a usare il profilo Globale.',
          style: TextStyle(fontSize: 14, height: 1.5, color: FD.muted),
        ),
        actions: [
          FDButton(label: 'Annulla', onPressed: () => Navigator.of(context).pop(false)),
          FDButton(label: 'Elimina', filled: true, onPressed: () => Navigator.of(context).pop(true)),
        ],
      ),
    );
    if (ok == true) state.deleteProfile();
  }

  Future<void> _addSite(BuildContext context) async {
    final c = TextEditingController();
    final site = await showDialog<String>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.7),
      builder: (context) => _SmallDialog(
        title: 'Aggiungi sito',
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: c,
              autofocus: true,
              style: const TextStyle(fontSize: 16, color: FD.text),
              decoration: fdInput('es. gestionale.francescoferri.me'),
              onSubmitted: (v) => Navigator.of(context).pop(v),
            ),
            const SizedBox(height: 14),
            const Hint(
              'Il profilo si attiva quando il sito è aperto in Safari, Chrome, Edge, Brave, Arc o Vivaldi. '
              'La prima volta macOS chiede il permesso di guardare il browser.',
            ),
          ],
        ),
        actions: [FDButton(label: 'Aggiungi', filled: true, onPressed: () => Navigator.of(context).pop(c.text))],
      ),
    );
    if (site == null || site.trim().isEmpty || state.addSite(site) || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('«$site» non è un indirizzo valido.')));
  }

  Future<void> _addApp(BuildContext context) async {
    final app = await showDialog<AppRef>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.7),
      builder: (context) => _AddAppDialog(state: state),
    );
    if (app != null) state.addApp(app);
  }
}

class _AppsRow extends StatelessWidget {
  const _AppsRow({required this.state, required this.onAdd, required this.onAddSite});

  final AppState state;
  final VoidCallback onAddSite;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final p = state.profile;
    if (p.global) {
      return Text('VALE OVUNQUE · GLI ALTRI PROFILI CAMBIANO SOLO I TASTI CHE TOCCANO', style: FD.monoStyle(size: 9.5));
    }
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('SI ATTIVA IN', style: FD.monoStyle(size: 9.5)),
        const SizedBox(width: 4),
        for (final (label, remove) in [
          for (final a in p.apps) (a.name, () => state.removeApp(a)),
          for (final s in p.sites) (s, () => state.removeSite(s)),
        ])
          Container(
            padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
            decoration: BoxDecoration(border: Border.all(color: FD.line)),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label, style: const TextStyle(fontSize: 12, color: FD.text)),
                const SizedBox(width: 8),
                FDTextLink(label: '✕', size: 10, onTap: remove),
              ],
            ),
          ),
        FDTextLink(label: '+ App', onTap: onAdd),
        FDTextLink(label: '+ Sito', onTap: onAddSite),
        if (p.sites.isNotEmpty && state.siteDenied)
          FDTextLink(
            label: 'macOS non lascia vedere il sito: dai il permesso',
            arrow: true,
            onTap: () => state.engine.openPrivacySettings('automation'),
          ),
        if (p.apps.any((a) => a.bundleId == toccoBundleId))
          Text(
            'TOCCO NON CONTA: QUANDO SEI IN TOCCO VALE L\'APP DI PRIMA',
            style: FD.monoStyle(size: 9, color: FD.danger),
          ),
      ],
    );
  }
}

/// Dice da quale dispositivo stai scrivendo, se non è quello che stai guardando.
class _InputHint extends StatelessWidget {
  const _InputHint({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final from = state.lastInputDevice;
    final shown = state.device;
    if (from == null || from.id == shown?.id) return const SizedBox.shrink();
    // Su "Tutte le tastiere" va bene qualsiasi tastiera.
    if (shown != null && shown.all && !from.isMouse) return const SizedBox.shrink();
    final name = '${from.isMouse ? 'il mouse' : 'la tastiera'} «${from.name}»';
    final (String text, String action, VoidCallback onTap) = from.managed
        ? (
            'Stai usando $name: le modifiche che vedi qui non valgono per lei.',
            'Mostrala',
            () => state.selectDevice(from.id),
          )
        : (
            from.isMouse
                ? 'Stai usando $name, che Tocco non gestisce: i suoi pulsanti restano normali.'
                : 'Stai usando $name: valgono le regole di "Tutte le tastiere". Attivala per cambiarle solo per lei.',
            'Attivala',
            () => state.setManaged(from, true),
          );
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: FD.accent.withValues(alpha: 0.08),
        border: Border.all(color: FD.accent.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(text, style: const TextStyle(fontSize: 12.5, height: 1.4, color: FD.text)),
          ),
          const SizedBox(width: 16),
          FDTextLink(label: action, arrow: true, size: 10, onTap: onTap),
        ],
      ),
    );
  }
}

/// Dice chiaramente quando i tasti non possono cambiare, e perché.
class _EngineBanner extends StatelessWidget {
  const _EngineBanner({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final s = state.status;
    final (String text, String? action, VoidCallback? onTap) = switch (()) {
      _ when !state.enabled => (
        'Motore in pausa: i tasti non cambiano ancora. Puoi provarli lo stesso, si accendono sul disegno.',
        'Accendi',
        () => state.setEnabled(true),
      ),
      _ when !s.native => ('Anteprima: il motore non risponde, quindi i tasti non cambiano.', null, null),
      _ when !s.accessibility => (
        'Manca il permesso Accessibilità: senza, macOS non lascia cambiare i tasti. '
            'Dopo averlo dato, chiudi e riapri Tocco.',
        'Apri impostazioni',
        () => state.engine.openPrivacySettings('accessibility'),
      ),
      _ when !s.running => (
        'Il motore non è partito. Se hai appena ricompilato, togli Tocco da Accessibilità e rimettilo.',
        'Apri impostazioni',
        () => state.engine.openPrivacySettings('accessibility'),
      ),
      _ when !s.inputMonitoring => (
        'Manca Monitoraggio input: i tasti cambiano, ma su tutte le tastiere insieme.',
        'Apri impostazioni',
        () => state.engine.openPrivacySettings('inputMonitoring'),
      ),
      _ => ('', null, null),
    };
    if (text.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: FD.danger.withValues(alpha: 0.08),
        border: Border.all(color: FD.danger.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(text, style: const TextStyle(fontSize: 12.5, height: 1.4, color: FD.text)),
          ),
          if (action != null) ...[
            const SizedBox(width: 16),
            FDTextLink(label: action, arrow: true, size: 10, onTap: onTap!),
          ],
        ],
      ),
    );
  }
}

/// Le pagine della AULA F75 Max: tasti (sul Mac), luci, schermo, memoria, tastiera.
class _AulaTabs extends StatelessWidget {
  const _AulaTabs({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final a = state.aula;
    final s = a.status;
    final link = s.cable
        ? 'Cavo collegato'
        : s.receiver
        ? '2.4G collegato${a.battery == null ? '' : ' · ${a.battery}%'}'
        : 'Luci e schermo: collega il cavo';
    return Row(
      children: [
        for (final t in AulaTab.values) ...[
          FDChip(label: t.label, selected: a.tab == t, onTap: () => a.setTab(t)),
          const SizedBox(width: 6),
        ],
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            link.toUpperCase(),
            textAlign: TextAlign.right,
            overflow: TextOverflow.ellipsis,
            style: FD.monoStyle(size: 9.5, color: s.ready ? const Color(0xFF4DFF9A) : FD.muted),
          ),
        ),
      ],
    );
  }
}

class _DevicesRow extends StatelessWidget {
  const _DevicesRow({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final d = state.device;
    return Row(
      children: [
        Expanded(
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final m in state.managedDevices)
                FDChip(
                  label: '${m.isMouse ? '◉ ' : '⌨ '}${m.shortName}${state.isConnected(m) ? '' : ' · off'}',
                  selected: m.id == d?.id,
                  onTap: () => state.selectDevice(m.id),
                ),
            ],
          ),
        ),
        if (d != null && !d.isMouse && !d.all) ...[
          const SizedBox(width: 12),
          Text('LAYOUT', style: FD.monoStyle(size: 9.5)),
          const SizedBox(width: 12),
          for (final l in Layouts.keyboards) ...[
            Tooltip(
              message: l.name,
              child: FDChip(
                label: switch (l.id) {
                  'solidee65' => 'SOLIDEE',
                  'aulaf75max' => 'AULA',
                  _ => 'Standard',
                },
                selected: d.layoutId == l.id,
                onTap: () => state.setLayout(d, l.id),
              ),
            ),
            const SizedBox(width: 6),
          ],
        ],
      ],
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({this.mouse = false});

  final bool mouse;

  @override
  Widget build(BuildContext context) {
    Widget item(Color c, String label, {bool round = false}) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: c, shape: round ? BoxShape.circle : BoxShape.rectangle),
        ),
        const SizedBox(width: 8),
        Text(label.toUpperCase(), style: FD.monoStyle(size: 9)),
      ],
    );
    return Wrap(
      spacing: 22,
      runSpacing: 8,
      alignment: WrapAlignment.center,
      children: [
        item(FD.accent, 'Premuto'),
        if (!mouse) item(Solidee.hold, 'Tenuto premuto', round: true),
        item(FD.muted.withValues(alpha: 0.5), 'Dal Globale'),
        item(FD.danger, 'Disattivato'),
      ],
    );
  }
}

class _ChangesList extends StatelessWidget {
  const _ChangesList({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final layout = state.layout;
    final entries = state.currentLayer().entries.where((e) => layout.byId(e.key) != null).toList()
      ..sort((a, b) {
        final ka = layout.byId(a.key)!;
        final kb = layout.byId(b.key)!;
        return (ka.y * 1000 + ka.x).compareTo(kb.y * 1000 + kb.x);
      });
    final tabs = Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          FDChip(
            label: 'Modifiche · ${layerNames[state.layer]}  ${entries.length}',
            selected: !state.showLog,
            onTap: () => state.setShowLog(false),
          ),
          const SizedBox(width: 8),
          FDChip(label: 'Registro  ${state.log.length}', selected: state.showLog, onTap: () => state.setShowLog(true)),
        ],
      ),
    );
    if (state.showLog) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          tabs,
          if (state.log.isEmpty)
            const Hint(
              'Qui compare ogni tasto che Tocco ha cambiato davvero, con dispositivo, profilo e app. '
              'Premi un tasto che hai modificato: se non compare niente, Tocco non l\'ha intercettato.',
            )
          else
            Expanded(
              child: ListView.builder(
                itemCount: state.log.length,
                itemBuilder: (context, i) {
                  final e = state.log[i];
                  final t = e.time;
                  final hh =
                      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:${t.second.toString().padLeft(2, '0')}';
                  return Container(
                    padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
                    decoration: const BoxDecoration(
                      border: Border(bottom: BorderSide(color: FD.lineSoft)),
                    ),
                    child: Row(
                      children: [
                        SizedBox(width: 70, child: Text(hh, style: FD.monoStyle(size: 9.5))),
                        Container(
                          width: 64,
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(border: Border.all(color: FD.line)),
                          child: Text(
                            e.key.toUpperCase(),
                            overflow: TextOverflow.ellipsis,
                            style: FD.monoStyle(size: 9.5, color: FD.text),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            e.what,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13, color: FD.text),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(e.where.toUpperCase(), style: FD.monoStyle(size: 9)),
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        tabs,
        if (entries.isEmpty && layout.keys.any((k) => state.inheritedFor(k.id) != null))
          Hint(
            'Nessuna modifica solo per ${state.device?.shortName}: i tasti in grigio arrivano da '
            '${state.device?.all == true ? 'profilo Globale' : '"Tutte le tastiere" o dal profilo Globale'}. '
            'Cliccane uno per vedere cosa fa o cambiarlo solo qui.',
          )
        else if (entries.isEmpty)
          Hint(
            state.layer == 0
                ? 'Nessun tasto cambiato in questo profilo.'
                : 'Livello vuoto. Per usarlo, dai a un tasto la funzione "tenuto premuto → ${layerNames[state.layer]}".',
          )
        else
          Expanded(
            child: ListView.builder(
              itemCount: entries.length,
              itemBuilder: (context, i) {
                final e = entries[i];
                final k = layout.byId(e.key)!;
                final b = e.value;
                return _ChangeRow(
                  keyLabel: k.label.isEmpty ? 'Spazio' : k.label,
                  name: k.displayName,
                  tap: b.tap?.describe,
                  hold: b.hold?.describe,
                  selected: state.selectedKey?.id == k.id,
                  onTap: () => state.selectKey(k.id),
                );
              },
            ),
          ),
      ],
    );
  }
}

class _ChangeRow extends StatefulWidget {
  const _ChangeRow({
    required this.keyLabel,
    required this.name,
    required this.tap,
    required this.hold,
    required this.selected,
    required this.onTap,
  });

  final String keyLabel;
  final String name;
  final String? tap;
  final String? hold;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_ChangeRow> createState() => _ChangeRowState();
}

class _ChangeRowState extends State<_ChangeRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          decoration: BoxDecoration(
            color: widget.selected ? FD.surfaceHigh : (_hover ? FD.surface : Colors.transparent),
            border: const Border(bottom: BorderSide(color: FD.lineSoft)),
          ),
          child: Row(
            children: [
              Container(
                width: 64,
                padding: const EdgeInsets.symmetric(vertical: 5),
                alignment: Alignment.center,
                decoration: BoxDecoration(border: Border.all(color: FD.line)),
                child: Text(
                  widget.keyLabel.toUpperCase(),
                  overflow: TextOverflow.ellipsis,
                  style: FD.monoStyle(size: 9.5, color: FD.text),
                ),
              ),
              const SizedBox(width: 16),
              SizedBox(
                width: 130,
                child: Text(
                  widget.name,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, color: FD.muted),
                ),
              ),
              Text('→', style: FD.monoStyle(color: FD.accent)),
              const SizedBox(width: 12),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      if (widget.tap != null) TextSpan(text: widget.tap),
                      if (widget.tap != null && widget.hold != null) const TextSpan(text: '   '),
                      if (widget.hold != null)
                        TextSpan(
                          text: 'tenuto: ${widget.hold}',
                          style: const TextStyle(color: Solidee.hold),
                        ),
                    ],
                  ),
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, color: FD.text),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SmallDialog extends StatelessWidget {
  const _SmallDialog({required this.title, required this.body, required this.actions});

  final String title;
  final Widget body;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: FD.surface,
      shape: const RoundedRectangleBorder(side: BorderSide(color: FD.line)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title.toUpperCase(), style: FD.displayStyle(32)),
              const SizedBox(height: 20),
              body,
              const SizedBox(height: 28),
              Wrap(alignment: WrapAlignment.end, spacing: 12, children: actions),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddAppDialog extends StatefulWidget {
  const _AddAppDialog({required this.state});

  final AppState state;

  @override
  State<_AddAppDialog> createState() => _AddAppDialogState();
}

class _AddAppDialogState extends State<_AddAppDialog> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final front = s.frontApp;
    final apps = s.installedApps.where((a) => a.name.toLowerCase().contains(_q.toLowerCase())).toList();
    return _SmallDialog(
      title: 'Aggiungi app',
      actions: [FDButton(label: 'Chiudi', onPressed: () => Navigator.of(context).pop())],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            autofocus: true,
            style: const TextStyle(fontSize: 14, color: FD.text),
            decoration: fdInput('Cerca tra le app installate'),
            onChanged: (v) => setState(() => _q = v),
          ),
          const SizedBox(height: 12),
          Container(
            height: 280,
            decoration: BoxDecoration(border: Border.all(color: FD.line)),
            child: ListView(
              children: [
                if (front != null && _q.isEmpty && !apps.contains(front) && front.bundleId != toccoBundleId)
                  AppRow(app: front, trailing: 'in primo piano', onTap: () => Navigator.of(context).pop(front)),
                for (final a in apps)
                  AppRow(
                    app: a,
                    trailing: switch (s.ownerOf(a)) {
                      final o? when o.id == s.profile.id => 'già qui',
                      final o? => o.name,
                      null => null,
                    },
                    onTap: () => Navigator.of(context).pop(a),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          const Hint('Se un\'app è già in un altro profilo, si sposta qui.'),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------

class _TopBar extends StatelessWidget {
  const _TopBar({required this.state, required this.onAbout});

  final AppState state;
  final VoidCallback onAbout;

  @override
  Widget build(BuildContext context) {
    final managed = state.managedDevices;
    final online = managed.where(state.isConnected).length;
    final label = managed.isEmpty
        ? 'Nessun dispositivo'
        : '$online di ${managed.length} ${managed.length == 1 ? 'dispositivo collegato' : 'dispositivi collegati'}';
    return Container(
      height: 64,
      padding: EdgeInsets.only(left: Platform.isMacOS ? 88 : 28, right: 28),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: FD.lineSoft)),
      ),
      child: Row(
        children: [
          const ToccoIcon(size: 28),
          const SizedBox(width: 14),
          Text('TOCCO', style: FD.displayStyle(24)),
          const SizedBox(width: 16),
          Container(width: 1, height: 18, color: FD.line),
          const SizedBox(width: 16),
          Expanded(
            child: Text('LA TUA TASTIERA, SU MISURA', style: FD.monoStyle(size: 10), overflow: TextOverflow.ellipsis),
          ),
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: online > 0 ? const Color(0xFF4DFF9A) : FD.muted, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Text(label.toUpperCase(), style: FD.monoStyle(size: 10, color: FD.text)),
          const SizedBox(width: 28),
          SizedBox(
            width: 150,
            child: FDToggle(
              label: state.enabled ? 'Motore attivo' : 'Motore in pausa',
              value: state.enabled,
              onChanged: state.setEnabled,
            ),
          ),
          const SizedBox(width: 20),
          FDTextLink(label: 'Info', onTap: onAbout),
        ],
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 28),
      decoration: const BoxDecoration(
        color: Color(0xFF0A0A0A),
        border: Border(top: BorderSide(color: FD.lineSoft)),
      ),
      child: Row(
        children: [
          FDTextLink(label: '© ${DateTime.now().year} Francesco Design', size: 10, onTap: () => openLink(FDLinks.site)),
          const SizedBox(width: 20),
          const Expanded(
            child: Text(
              'Gratis. Nessun account. I tuoi tasti restano sul tuo Mac.',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, color: FD.muted),
            ),
          ),
          for (final social in FDLinks.socials) ...[
            const SizedBox(width: 18),
            FDTextLink(label: social.label, size: 10, onTap: () => openLink(social.uri)),
          ],
          const SizedBox(width: 18),
          Container(width: 1, height: 14, color: FD.line),
          const SizedBox(width: 18),
          FDTextLink(label: 'francescoferri.me', size: 10, arrow: true, onTap: () => openLink(FDLinks.site)),
        ],
      ),
    );
  }
}
