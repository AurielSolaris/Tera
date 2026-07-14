import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/user_profile.dart';
import '../../providers.dart';
import '../../theme/tera_theme.dart';

final _usernamePattern = RegExp(r'^[a-zA-Z0-9_\- ]{2,30}$');

const _usernameError =
    'Username must be 2–30 characters and can only contain letters, '
    'numbers, spaces, hyphens, and underscores.';
const _ageError = 'Please enter a valid age between 13 and 120.';
const _customGenderError = 'Please enter a custom gender (1–30 characters).';

bool isValidUsername(String raw) {
  final value = raw.trim();
  return value == raw.trimLeft().trimRight() &&
      _usernamePattern.hasMatch(value);
}

/// Page 1: You — `/onboarding/you`.
class YouPage extends ConsumerStatefulWidget {
  const YouPage({super.key});

  @override
  ConsumerState<YouPage> createState() => _YouPageState();
}

class _YouPageState extends ConsumerState<YouPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _username;
  late final TextEditingController _age;
  late final TextEditingController _customGender;
  late final TextEditingController _pronouns;
  String? _gender;

  @override
  void initState() {
    super.initState();
    final draft = ref.read(onboardingDraftProvider);
    _username = TextEditingController(text: draft.username);
    _age = TextEditingController(text: draft.age?.toString() ?? '');
    _customGender = TextEditingController(text: draft.customGender ?? '');
    _pronouns = TextEditingController(text: draft.pronouns ?? '');
    _gender = draft.gender;
    _username.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _username.dispose();
    _age.dispose();
    _customGender.dispose();
    _pronouns.dispose();
    super.dispose();
  }

  /// Single-page onboarding (Beta Finalizing § 1): no global yume type —
  /// relationships live on each partner, so You is the only page.
  void _finish() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final ageText = _age.text.trim();
    final pronouns = _pronouns.text.trim();
    final notifier = ref.read(onboardingDraftProvider.notifier);
    notifier.saveYou(
      username: _username.text.trim(),
      age: ageText.isEmpty ? null : int.tryParse(ageText),
      gender: _gender,
      customGender: _customGender.text.trim().isEmpty
          ? null
          : _customGender.text.trim(),
      pronouns: pronouns.isEmpty ? null : pronouns,
    );
    ref
        .read(profileProvider.notifier)
        .completeOnboarding(ref.read(onboardingDraftProvider));
    context.go('/dashboard');
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<TeraColors>()!;
    final theme = ref.watch(activeThemeProvider);
    final canContinue = isValidUsername(_username.text.trim());

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Form(
              key: _formKey,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              child:
                  ListView(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 32,
                        ),
                        children: [
                          Text(
                            theme == AppTheme.roseQuartz
                                ? '\u{1F338}'
                                : '\u{1F4A0}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 44),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'Tell us about you',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              color: colors.text,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '(You can change this anytime)',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 14,
                              color: colors.textMuted,
                            ),
                          ),
                          const SizedBox(height: 32),
                          TextFormField(
                            controller: _username,
                            maxLength: 30,
                            decoration: const InputDecoration(
                              labelText: 'Username *',
                              helperText: 'This is how Tera addresses you.',
                              counterText: '',
                            ),
                            validator: (value) =>
                                isValidUsername((value ?? '').trim())
                                ? null
                                : _usernameError,
                          ),
                          const SizedBox(height: 20),
                          TextFormField(
                            controller: _age,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            decoration: const InputDecoration(
                              labelText: 'Age (optional)',
                              helperText:
                                  'Only used for age-appropriate defaults. Never shared.',
                            ),
                            validator: (value) {
                              final text = (value ?? '').trim();
                              if (text.isEmpty) return null;
                              final age = int.tryParse(text);
                              if (age == null || age < 13 || age > 120) {
                                return _ageError;
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 20),
                          DropdownButtonFormField<String>(
                            initialValue: _gender,
                            decoration: const InputDecoration(
                              labelText: 'Gender',
                            ),
                            items: [
                              for (final preset in genderPresets)
                                DropdownMenuItem(
                                  value: preset,
                                  child: Text(preset),
                                ),
                            ],
                            onChanged: (value) =>
                                setState(() => _gender = value),
                          ),
                          AnimatedSize(
                            duration: const Duration(milliseconds: 200),
                            curve: Curves.easeOut,
                            alignment: Alignment.topCenter,
                            child: _gender == 'Custom'
                                ? Padding(
                                    padding: const EdgeInsets.only(top: 12),
                                    child: TextFormField(
                                      controller: _customGender,
                                      maxLength: 30,
                                      decoration: const InputDecoration(
                                        labelText: 'Custom',
                                        counterText: '',
                                      ),
                                      validator: (value) {
                                        if (_gender != 'Custom') return null;
                                        final text = (value ?? '').trim();
                                        if (text.isEmpty || text.length > 30) {
                                          return _customGenderError;
                                        }
                                        return null;
                                      },
                                    ),
                                  )
                                : const SizedBox(width: double.infinity),
                          ),
                          const SizedBox(height: 20),
                          TextFormField(
                            controller: _pronouns,
                            maxLength: 30,
                            decoration: const InputDecoration(
                              labelText: 'Pronouns (optional)',
                              helperText: 'e.g. she/her, they/them, he/they',
                              counterText: '',
                            ),
                          ),
                          const SizedBox(height: 28),
                          Text(
                            'Choose your palette',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                              color: colors.text,
                            ),
                          ),
                          const SizedBox(height: 12),
                          SegmentedButton<AppTheme>(
                            segments: const [
                              ButtonSegment(
                                value: AppTheme.roseQuartz,
                                label: Text('\u{1F338} Rose Quartz'),
                              ),
                              ButtonSegment(
                                value: AppTheme.sapphireMist,
                                label: Text('\u{1F4A0} Sapphire Mist'),
                              ),
                            ],
                            selected: {
                              ref.watch(
                                onboardingDraftProvider.select(
                                  (d) => d.appTheme,
                                ),
                              ),
                            },
                            showSelectedIcon: false,
                            onSelectionChanged: (selection) => ref
                                .read(onboardingDraftProvider.notifier)
                                .setTheme(selection.first),
                          ),
                          const SizedBox(height: 28),
                          Text(
                            'Do you share your ship?',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                              color: colors.text,
                            ),
                          ),
                          const SizedBox(height: 12),
                          SegmentedButton<SharingMode>(
                            segments: const [
                              ButtonSegment(
                                value: SharingMode.yes,
                                label: Text('Yes'),
                              ),
                              ButtonSegment(
                                value: SharingMode.partial,
                                label: Text('Partial'),
                              ),
                              ButtonSegment(
                                value: SharingMode.no,
                                label: Text('No'),
                              ),
                            ],
                            selected: {
                              ref.watch(
                                onboardingDraftProvider.select(
                                  (d) => d.sharingMode,
                                ),
                              ),
                            },
                            showSelectedIcon: false,
                            onSelectionChanged: (selection) => ref
                                .read(onboardingDraftProvider.notifier)
                                .setSharingMode(selection.first),
                          ),
                          const SizedBox(height: 32),
                          FilledButton(
                            onPressed: canContinue ? _finish : null,
                            child: const Text('Finish'),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            '* Required field',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              color: colors.textMuted,
                            ),
                          ),
                          Text(
                            'Each partner carries their own relationship '
                            'type — add them from the dashboard.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              color: colors.textMuted,
                            ),
                          ),
                        ],
                      )
                      .animate()
                      .fadeIn(duration: 350.ms, curve: Curves.easeOut)
                      .slideY(begin: 0.03, end: 0),
            ),
          ),
        ),
      ),
    );
  }
}
