import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/widgets/avatar_selector.dart';
import '../../../core/widgets/loading_button.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../models/enums.dart';
import '../bloc/profile_cubit.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final TextEditingController _name;
  late final TextEditingController _bio;
  late final TextEditingController _country;

  final _goals = TextEditingController();
  final _interestsField = TextEditingController();

  EnglishLevel _level = EnglishLevel.b1;

  bool _showAge = false;
  bool _showGender = true;
  bool _busy = false;
  bool _didInit = false;
  bool _choosingAvatar = false;

  String? _selectedAvatar;

  static const Color _backgroundColor = Color(0xFF0B1020);
  static const Color _surfaceColor = Color(0xFF151B30);
  static const Color _primaryColor = Color(0xFF9B8CFF);
  static const Color _textColor = Color(0xFFF5F6FF);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (_didInit) return;
    _didInit = true;

    final profile = context.read<ProfileCubit>().state.value?.profile;

    _name = TextEditingController(text: profile?.name ?? '');
    _bio = TextEditingController(text: profile?.bio ?? '');
    _country = TextEditingController(text: profile?.country ?? '');

    _selectedAvatar = profile?.avatar;

    _goals.text = (profile?.conversationGoals ?? []).join(', ');
    _level = profile?.englishLevel ?? EnglishLevel.b1;
    _showAge = profile?.showAge ?? false;
    _showGender = profile?.showGender ?? true;
  }

  @override
  void dispose() {
    _name.dispose();
    _bio.dispose();
    _country.dispose();
    _goals.dispose();
    _interestsField.dispose();

    super.dispose();
  }

  void _pickAvatar() {
    setState(() {
      _choosingAvatar = true;
    });
  }

  void _backToProfile() {
    setState(() {
      _choosingAvatar = false;
    });
  }

  Future<void> _save() async {
    if (_busy) return;

    setState(() {
      _busy = true;
    });

    try {
      final goals =
          _goals.text
              .split(',')
              .map((e) => e.trim())
              .where((e) => e.isNotEmpty)
              .toList();

      final newInterests =
          _interestsField.text
              .split(',')
              .map((e) => e.trim().toLowerCase())
              .where((e) => e.isNotEmpty)
              .toList();

      final patch = <String, dynamic>{
        'name': _name.text.trim(),
        if (_bio.text.trim().isNotEmpty) 'bio': _bio.text.trim(),
        if (_country.text.trim().isNotEmpty) 'country': _country.text.trim(),
        'englishLevel': _level.api,
        'conversationGoals': goals,
        if (newInterests.isNotEmpty) 'interests': newInterests,
        'showAge': _showAge,
        'showGender': _showGender,
        if (_selectedAvatar != null) 'avatar': _selectedAvatar,
      };

      await context.read<ProfileCubit>().save(patch);

      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Profile saved')));

      context.pop();
    } on ApiException catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Something went wrong. Please try again.'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  Widget _buildAvatarSelection(ThemeData theme) {
    final colorScheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 24),

        Text(
          'Choose your avatar',
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
            color: colorScheme.onSurface,
          ),
        ),

        const SizedBox(height: 8),

        Text(
          'Select an avatar for your profile',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),

        const SizedBox(height: 28),

        AvatarSelector(
          selected: _selectedAvatar,
          onSelected: (avatarId) {
            setState(() {
              _selectedAvatar = avatarId;
            });
          },
        ),

        const SizedBox(height: 28),

        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _backToProfile,
                style: OutlinedButton.styleFrom(
                  foregroundColor: colorScheme.primary,
                  side: BorderSide(color: colorScheme.primary),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text('Back'),
              ),
            ),

            const SizedBox(width: 12),

            Expanded(
              child: FilledButton(
                onPressed: _selectedAvatar == null ? null : _backToProfile,
                style: FilledButton.styleFrom(
                  backgroundColor: colorScheme.primary,
                  foregroundColor: colorScheme.onPrimary,
                  disabledBackgroundColor: colorScheme.surfaceContainerHighest,
                  disabledForegroundColor: colorScheme.onSurfaceVariant,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text('Continue'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildProfileForm(ThemeData theme, dynamic profile) {
    final colorScheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Avatar preview
        Center(
          child: Column(
            children: [
              UserAvatar(
                url: _selectedAvatar ?? profile?.avatar,
                name: _name.text,
                radius: 44,
              ),

              TextButton.icon(
                onPressed: _pickAvatar,
                style: TextButton.styleFrom(
                  foregroundColor: colorScheme.primary,
                ),
                icon: const Icon(Icons.edit_rounded),
                label: const Text('Edit'),
              ),
            ],
          ),
        ),

        const SizedBox(height: 24),

        // Name
        TextFormField(
          controller: _name,
          style: const TextStyle(color: _textColor),
          decoration: const InputDecoration(
            labelText: 'Name',
            prefixIcon: Icon(Icons.person_outline_rounded),
          ),
        ),

        const SizedBox(height: 14),

        // Bio
        TextFormField(
          controller: _bio,
          maxLines: 3,
          maxLength: 500,
          style: const TextStyle(color: _textColor),
          decoration: const InputDecoration(
            labelText: 'Bio',
            alignLabelWithHint: true,
            prefixIcon: Icon(Icons.description_outlined),
          ),
        ),

        const SizedBox(height: 6),

        // Country
        TextFormField(
          controller: _country,
          style: const TextStyle(color: _textColor),
          decoration: const InputDecoration(
            labelText: 'Country',
            prefixIcon: Icon(Icons.public_rounded),
          ),
        ),

        const SizedBox(height: 14),

        // English level
        DropdownButtonFormField<EnglishLevel>(
          value: _level,
          decoration: const InputDecoration(
            labelText: 'English level',
            prefixIcon: Icon(Icons.language_rounded),
          ),
          dropdownColor: _surfaceColor,
          style: const TextStyle(color: _textColor),
          items:
              EnglishLevel.values
                  .map(
                    (e) => DropdownMenuItem(
                      value: e,
                      child: Text('${e.api} (CEFR)'),
                    ),
                  )
                  .toList(),
          onChanged: (value) {
            if (value != null) {
              setState(() {
                _level = value;
              });
            }
          },
        ),

        const SizedBox(height: 14),

        // Conversation goals
        TextFormField(
          controller: _goals,
          style: const TextStyle(color: _textColor),
          decoration: const InputDecoration(
            labelText: 'Goals (comma separated)',
            prefixIcon: Icon(Icons.flag_outlined),
          ),
        ),

        const SizedBox(height: 14),

        // Interests
        TextFormField(
          controller: _interestsField,
          style: const TextStyle(color: _textColor),
          decoration: const InputDecoration(
            labelText: 'Add interests (comma separated)',
            prefixIcon: Icon(Icons.interests_outlined),
          ),
        ),

        const SizedBox(height: 6),

        // Privacy settings
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          activeColor: colorScheme.primary,
          title: const Text('Show my age'),
          value: _showAge,
          onChanged: (value) {
            setState(() {
              _showAge = value;
            });
          },
        ),

        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          activeColor: colorScheme.primary,
          title: const Text('Show my gender'),
          value: _showGender,
          onChanged: (value) {
            setState(() {
              _showGender = value;
            });
          },
        ),

        const SizedBox(height: 16),

        // Save changes
        LoadingButton(label: 'Save changes', loading: _busy, onPressed: _save),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<ProfileCubit>().state.value?.profile;

    final baseTheme = Theme.of(context);

    final theme = baseTheme.copyWith(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: _backgroundColor,
      colorScheme: baseTheme.colorScheme.copyWith(
        brightness: Brightness.dark,
        primary: _primaryColor,
        onPrimary: _backgroundColor,
        surface: _surfaceColor,
        onSurface: _textColor,
        onSurfaceVariant: const Color(0xFF9AA3B8),
        outline: const Color(0xFF353D56),
        outlineVariant: const Color(0xFF353D56),
      ),
      textTheme: baseTheme.textTheme.apply(
        bodyColor: _textColor,
        displayColor: _textColor,
      ),
      inputDecorationTheme: baseTheme.inputDecorationTheme.copyWith(
        filled: true,
        fillColor: _surfaceColor,
        labelStyle: const TextStyle(color: Color(0xFF9AA3B8)),
        hintStyle: const TextStyle(color: Color(0xFF737D95)),
        prefixIconColor: const Color(0xFF9AA3B8),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFF353D56)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: _primaryColor, width: 1.5),
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      ),
      appBarTheme: baseTheme.appBarTheme.copyWith(
        backgroundColor: _backgroundColor,
        foregroundColor: _textColor,
        elevation: 0,
        centerTitle: false,
      ),
    );

    return Theme(
      data: theme,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: const Color(0xFF0B1020),
          foregroundColor: Colors.white,

          iconTheme: const IconThemeData(color: Colors.white),

          title: Text(
            _choosingAvatar ? 'Choose avatar' : 'Edit profile',
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),

          leading:
              _choosingAvatar
                  ? IconButton(
                    icon: const Icon(
                      Icons.arrow_back_rounded,
                      color: Colors.white,
                    ),
                    onPressed: _backToProfile,
                  )
                  : null,
        ),

        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            if (_choosingAvatar)
              _buildAvatarSelection(theme)
            else
              _buildProfileForm(theme, profile),
          ],
        ),
      ),
    );
  }
}
