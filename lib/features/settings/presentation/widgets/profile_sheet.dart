import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/form_sheet.dart';
import '../../../../core/widgets/notice.dart';
import '../../../../providers/auth_provider.dart';
import '../../../../providers/profile_provider.dart';
import '../../../../core/l10n/tr.dart';

/// Nothing changes until Save is tapped.
class ProfileSheet extends ConsumerStatefulWidget {
  const ProfileSheet({super.key});

  @override
  ConsumerState<ProfileSheet> createState() => _ProfileSheetState();
}

class _ProfileSheetState extends ConsumerState<ProfileSheet> {
  late final _name = TextEditingController(text: ref.read(userProfileProvider).name);
  ({XFile file, Uint8List bytes})? _picked;
  bool _removed = false;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    try {
      // The gallery and the cropper are other activities; coming back from
      // them should not ask for the PIN.
      final picked = await ref.read(authProvider.notifier).withoutAutoLock(_pickAndCrop);
      if (picked == null || !mounted) return;
      setState(() {
        _picked = picked;
        _removed = false;
      });
    } catch (e) {
      debugPrint('Picking a photo failed: $e');
      if (mounted) showNotice(context, tr('Could not use that photo. Please try another one.'));
    }
  }

  Future<({XFile file, Uint8List bytes})?> _pickAndCrop() async {
    final photo = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 2000, maxHeight: 2000);
    if (photo == null) return null;
    if (kIsWeb) return (file: photo, bytes: await photo.readAsBytes());
    // It is always shown in a circle, so it is cropped in one.
    final cropped = await ImageCropper().cropImage(
      sourcePath: photo.path,
      maxWidth: 512,
      maxHeight: 512,
      aspectRatio: const CropAspectRatio(ratioX: 1, ratioY: 1),
      uiSettings: [
        AndroidUiSettings(
          toolbarTitle: tr('Crop photo'),
          hideBottomControls: true,
          lockAspectRatio: true,
          cropStyle: CropStyle.circle,
        ),
        IOSUiSettings(title: tr('Crop photo'), aspectRatioLockEnabled: true, cropStyle: CropStyle.circle),
      ],
    );
    return cropped == null ? null : (file: XFile(cropped.path), bytes: await cropped.readAsBytes());
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final profile = ref.read(userProfileProvider.notifier);
    await profile.saveName(_name.text);
    if (_picked case final picked?) {
      await profile.saveProfileImage(picked.file, imageBytes: picked.bytes);
    } else if (_removed) {
      await profile.removeProfileImage();
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final image = _picked != null
        ? MemoryImage(_picked!.bytes)
        : (_removed ? null : ref.watch(userProfileProvider).imageProvider);
    final name = _name.text.trim();

    return FormSheet(
      title: tr('Your profile'),
      children: [
        Center(
          child: Semantics(
            button: true,
            label: tr('Change photo'),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: _pick,
              child: CircleAvatar(
                radius: 44,
                backgroundColor: scheme.primary.withValues(alpha: 0.12),
                backgroundImage: image,
                child: image != null
                    ? null
                    : Text(
                        name.isEmpty ? '+' : name.characters.first.toUpperCase(),
                        style: AppTypography.headingLarge.copyWith(color: scheme.primary),
                      ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Center(
          child: Wrap(
            alignment: WrapAlignment.center,
            children: [
              TextButton(onPressed: _pick, child: Text(image == null ? tr('Add photo') : tr('Change photo'))),
              if (image != null)
                TextButton(
                  onPressed: () => setState(() {
                    _picked = null;
                    _removed = true;
                  }),
                  child: Text(tr('Remove photo'), style: TextStyle(color: scheme.error)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _name,
          maxLength: 40,
          textCapitalization: TextCapitalization.words,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(labelText: tr('Your name'), counterText: ''),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: FilledButton(onPressed: _saving ? null : _save, child: Text(tr('Save'))),
        ),
      ],
    );
  }
}
