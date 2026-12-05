import 'package:flutter/material.dart';

import '../../models/nav_models.dart';
import '../../state/navigation_controller.dart';
import '../theme/rotaz_theme.dart';

class SettingsAccountSheet extends StatefulWidget {
  const SettingsAccountSheet({
    super.key,
    required this.controller,
  });

  final NavigationController controller;

  @override
  State<SettingsAccountSheet> createState() => _SettingsAccountSheetState();
}

class _SettingsAccountSheetState extends State<SettingsAccountSheet> {
  final TextEditingController _emailCtrl = TextEditingController();
  final TextEditingController _passCtrl = TextEditingController();
  final TextEditingController _nameCtrl = TextEditingController();

  bool _isSignUpMode = false;
  bool _busyAuth = false;
  String? _feedback;
  bool _feedbackIsError = false;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitAuth() async {
    final email = _emailCtrl.text.trim();
    final pass = _passCtrl.text;
    if (email.isEmpty || pass.length < 6) {
      setState(() {
        _feedbackIsError = true;
        _feedback = 'Informe um e-mail válido e senha com ao menos 6 dígitos.';
      });
      return;
    }

    setState(() {
      _busyAuth = true;
      _feedback = null;
    });
    try {
      if (_isSignUpMode) {
        await widget.controller.signUpDriver(
          email: email,
          password: pass,
          displayName: _nameCtrl.text.trim().isNotEmpty
              ? _nameCtrl.text.trim()
              : email.split('@').first,
        );
      } else {
        await widget.controller.signInDriver(email: email, password: pass);
      }
      if (!mounted) return;
      setState(() {
        _busyAuth = false;
        _feedbackIsError = false;
        _feedback = _isSignUpMode
            ? 'Conta de motorista criada com sucesso!'
            : 'Login efetuado!';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busyAuth = false;
        _feedbackIsError = true;
        _feedback = e.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final c = widget.controller;
        final account = c.driverAccount;
        final voices = c.availablePtVoices;

        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.86,
          minChildSize: 0.55,
          maxChildSize: 0.95,
          builder: (_, scrollController) {
            return Container(
              decoration: const BoxDecoration(
                color: RotaZTheme.surfaceDark,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                border: Border(
                  top: BorderSide(color: RotaZTheme.borderHairline),
                ),
              ),
              child: ListView(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 32),
                children: [
                  Center(
                    child: Container(
                      width: 44,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.25),
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Configurações & Conta',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 16),

                  // 1. Modo 3D
                  _SectionBox(
                    title: 'MODO DE VISUALIZAÇÃO',
                    child: SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      activeThumbColor: RotaZTheme.brandVolt,
                      title: const Text(
                        'Modo de navegação 3D',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14.5,
                        ),
                      ),
                      subtitle: Text(
                        'Perspectiva inclinada de direção em tempo real',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.white.withValues(alpha: 0.65),
                        ),
                      ),
                      value: c.is3DMode,
                      onChanged: (_) => c.toggle3DMode(),
                    ),
                  ),

                  const SizedBox(height: 14),

                  // 2. Voz do Guia & Alertas Falados
                  _SectionBox(
                    title: 'VOZ & ALERTAS FALADOS (PT-BR)',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: VoiceGender.values.map((gender) {
                            final selected = c.voiceGender == gender;
                            return Expanded(
                              child: Padding(
                                padding: EdgeInsets.only(
                                  right: gender == VoiceGender.female ? 8 : 0,
                                ),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(12),
                                  onTap: () => c.setVoiceGender(gender),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 200),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                      horizontal: 10,
                                    ),
                                    decoration: BoxDecoration(
                                      color: selected
                                          ? RotaZTheme.brandVolt
                                              .withValues(alpha: 0.18)
                                          : Colors.white
                                              .withValues(alpha: 0.05),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: selected
                                            ? RotaZTheme.brandVolt
                                            : RotaZTheme.borderHairline,
                                        width: selected ? 1.6 : 1,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          gender.icon,
                                          size: 18,
                                          color: selected
                                              ? RotaZTheme.brandVolt
                                              : Colors.white70,
                                        ),
                                        const SizedBox(width: 6),
                                        Flexible(
                                          child: Text(
                                            'Voz ${gender.label}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w800,
                                              color: selected
                                                  ? RotaZTheme.brandVolt
                                                  : Colors.white,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 8),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          activeThumbColor: RotaZTheme.brandVolt,
                          title: const Text(
                            'Alertas por voz na via',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                            ),
                          ),
                          subtitle: Text(
                            'Avisa radar, polícia, buraco, acidente, alagamento e excesso de velocidade',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: Colors.white.withValues(alpha: 0.62),
                            ),
                          ),
                          value: c.voiceAlertsEnabled,
                          onChanged: c.setVoiceAlertsEnabled,
                        ),
                        if (voices.length > 1) ...[
                          const SizedBox(height: 6),
                          Text(
                            'Vozes pt-BR disponíveis no aparelho:',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: Colors.white.withValues(alpha: 0.62),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: voices.take(6).map((v) {
                              final picked = c.selectedVoiceName == v.name;
                              final shortName = v.name.length > 18
                                  ? v.name.substring(v.name.length - 16)
                                  : v.name;
                              return ChoiceChip(
                                selected: picked,
                                selectedColor:
                                    RotaZTheme.brandVolt.withValues(alpha: 0.28),
                                label: Text(
                                  '${v.isLikelyMale ? "M" : "F"} • $shortName',
                                  style: const TextStyle(fontSize: 11),
                                ),
                                onSelected: (_) => c.setSpecificVoice(v),
                              );
                            }).toList(),
                          ),
                        ],
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: c.testVoiceSample,
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: RotaZTheme.brandVolt,
                                  side: BorderSide(
                                    color: RotaZTheme.brandVolt
                                        .withValues(alpha: 0.55),
                                  ),
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 11),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                icon: const Icon(
                                  Icons.volume_up_rounded,
                                  size: 17,
                                ),
                                label: const FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    'Testar voz',
                                    style:
                                        TextStyle(fontWeight: FontWeight.w800),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: c.testVoiceAlertSample,
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: RotaZTheme.signalCoral,
                                  side: BorderSide(
                                    color: RotaZTheme.signalCoral
                                        .withValues(alpha: 0.65),
                                  ),
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 11),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                icon: const Icon(
                                  Icons.campaign_rounded,
                                  size: 17,
                                ),
                                label: const FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    'Testar alerta',
                                    style:
                                        TextStyle(fontWeight: FontWeight.w800),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 14),

                  // 3. Conta de Motorista & Telemetria (sem expor URL/Chaves técnicas)
                  _SectionBox(
                    title: 'CONTA DE MOTORISTA & COMUNIDADE',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          activeThumbColor: RotaZTheme.brandVolt,
                          title: const Text(
                            'Telemetria anônima de trânsito',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                            ),
                          ),
                          subtitle: Text(
                            'Ajuda a calcular velocidade média e fluidez das vias ao vivo',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: Colors.white.withValues(alpha: 0.62),
                            ),
                          ),
                          value: c.telemetryEnabled,
                          onChanged: c.setTelemetryEnabled,
                        ),
                        const SizedBox(height: 10),
                        if (account != null) ...[
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color:
                                  RotaZTheme.brandVolt.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: RotaZTheme.brandVolt
                                    .withValues(alpha: 0.45),
                              ),
                            ),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  backgroundColor: RotaZTheme.brandVolt,
                                  child: Text(
                                    account.displayName.isNotEmpty
                                        ? account.displayName[0].toUpperCase()
                                        : 'M',
                                    style: const TextStyle(
                                      color: RotaZTheme.bgDark,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        account.displayName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 14.5,
                                        ),
                                      ),
                                      Text(
                                        '${account.points} pts • ${account.reportsCount} alertas',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: RotaZTheme.brandVolt,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                TextButton(
                                  onPressed: c.signOutDriver,
                                  child: const Text('Sair'),
                                ),
                              ],
                            ),
                          ),
                        ] else ...[
                          Text(
                            _isSignUpMode
                                ? 'Criar conta de motorista'
                                : 'Entrar na conta de motorista',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 8),
                          if (_isSignUpMode) ...[
                            _DarkInput(
                              controller: _nameCtrl,
                              hint: 'Seu apelido de motorista',
                            ),
                            const SizedBox(height: 8),
                          ],
                          _DarkInput(
                            controller: _emailCtrl,
                            hint: 'E-mail',
                            keyboardType: TextInputType.emailAddress,
                          ),
                          const SizedBox(height: 8),
                          _DarkInput(
                            controller: _passCtrl,
                            hint: 'Senha (mín. 6 caracteres)',
                            obscure: true,
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton(
                                  onPressed: _busyAuth ? null : _submitAuth,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: RotaZTheme.brandVolt,
                                    foregroundColor: RotaZTheme.bgDark,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                  child: Text(
                                    _busyAuth
                                        ? 'Aguarde...'
                                        : (_isSignUpMode
                                            ? 'Criar Conta'
                                            : 'Entrar'),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              TextButton(
                                onPressed: () => setState(
                                  () => _isSignUpMode = !_isSignUpMode,
                                ),
                                child: Text(
                                  _isSignUpMode ? 'Já tenho conta' : 'Cadastrar',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                            ],
                          ),
                        ],
                        if (_feedback != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            _feedback!,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: _feedbackIsError
                                  ? const Color(0xFFFCA5A5)
                                  : RotaZTheme.brandVolt,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _SectionBox extends StatelessWidget {
  const _SectionBox({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.045),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: RotaZTheme.borderHairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.9,
                color: RotaZTheme.brandVolt.withValues(alpha: 0.85),
              ),
            ),
            const SizedBox(height: 10),
            child,
          ],
        ),
      ),
    );
  }
}

class _DarkInput extends StatelessWidget {
  const _DarkInput({
    required this.controller,
    required this.hint,
    this.obscure = false,
    this.keyboardType,
  });

  final TextEditingController controller;
  final String hint;
  final bool obscure;
  final TextInputType? keyboardType;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      obscureText: obscure,
      keyboardType: keyboardType,
      style: const TextStyle(fontSize: 13.5, color: Colors.white),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(
          fontSize: 12.5,
          color: Colors.white.withValues(alpha: 0.4),
        ),
        filled: true,
        fillColor: RotaZTheme.bgDark.withValues(alpha: 0.75),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: RotaZTheme.borderHairline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: RotaZTheme.borderHairline),
        ),
      ),
    );
  }
}
