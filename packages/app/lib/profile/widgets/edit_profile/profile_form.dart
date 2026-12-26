import 'package:hollybike/theme/spacing.dart';
import 'package:hollybike/theme/widgets/brand.dart';
import 'package:hollybike/ui/widgets/inputs/glass_input_decoration.dart';
import 'package:material_ui/material_ui.dart';

/// The title can wrap independently of the form, including at large font sizes.
class ProfileFormPage extends StatelessWidget {
  const ProfileFormPage({
    super.key,
    required this.title,
    required this.child,
    this.busy = false,
  });

  final String title;
  final Widget child;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final header = Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 16, 8),
      child: Row(
        children: [
          const BackButton(),
          const SizedBox(width: 8),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(fontSize: 20),
              ),
            ),
          ),
        ],
      ),
    );
    return Scaffold(
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: AbsorbPointer(
              absorbing: busy,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  // In landscape the keyboard can leave less than a single field
                  // below the toolbar. Scroll the title with the form there.
                  final compact = constraints.maxHeight < 220;
                  return Column(
                    children: [
                      if (!compact) header,
                      Expanded(
                        child: SingleChildScrollView(
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (compact) header,
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  RideSpacing.inset,
                                  4,
                                  RideSpacing.inset,
                                  RideSpacing.section,
                                ),
                                child: child,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ProfileFormIdentity extends StatelessWidget {
  const ProfileFormIdentity({
    super.key,
    required this.leading,
    required this.name,
    required this.detail,
    this.onPhoto,
  });

  final Widget leading;
  final String name;
  final String detail;
  final VoidCallback? onPhoto;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final subtitle = Text(
      detail.replaceFirst('@', '\u200B@'),
      semanticsLabel: detail,
      style: theme.textTheme.bodyMedium?.copyWith(
        color: scheme.onPrimaryContainer,
      ),
    );
    final wideText = MediaQuery.textScalerOf(context).scale(14) > 18;
    final separate =
        onPhoto == null && (wideText || MediaQuery.sizeOf(context).width < 365);
    return Material(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: scheme.secondary.withValues(alpha: .24)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          const Positioned.fill(child: RideBackdrop()),
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onPhoto,
              child: Padding(
                padding: const EdgeInsets.all(RideSpacing.inset),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        leading,
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                style: theme.textTheme.titleMedium,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (!separate) subtitle,
                              if (onPhoto != null) ...[
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Icon(
                                      Icons.camera_alt_outlined,
                                      size: 18,
                                      color: scheme.secondary,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        'Changer la photo',
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(color: scheme.secondary),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (separate) ...[const SizedBox(height: 8), subtitle],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Permanent labels leave the full input width for editing and visibility controls.
class ProfileField extends StatelessWidget {
  const ProfileField({
    super.key,
    required this.label,
    required this.child,
    this.detail,
  });

  final String label;
  final Widget child;
  final Widget? detail;

  static InputDecoration decoration(
    BuildContext context, {
    Widget? suffixIcon,
    String? hint,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return buildGlassInputDecoration(context, suffixIcon: suffixIcon).copyWith(
      fillColor: scheme.primaryContainer,
      hintText: hint,
      hintStyle: TextStyle(color: scheme.onPrimaryContainer, fontSize: 14),
      hintMaxLines: 2,
      errorMaxLines: 5,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            ExcludeSemantics(
              child: Text(label, style: theme.textTheme.titleSmall),
            ),
            if (detail != null)
              DefaultTextStyle(
                style: theme.textTheme.bodySmall!.copyWith(
                  color: theme.colorScheme.onPrimaryContainer,
                ),
                child: detail!,
              ),
          ],
        ),
        const SizedBox(height: RideSpacing.small),
        Semantics(label: label, child: child),
      ],
    );
  }
}

class ProfileFormError extends StatelessWidget {
  const ProfileFormError(this.message, {super.key});
  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: RideSpacing.gap),
        child: Row(
          children: [
            Icon(Icons.error_outline_rounded, size: 20, color: scheme.error),
            const SizedBox(width: RideSpacing.small),
            Expanded(
              child: Text(message, style: TextStyle(color: scheme.error)),
            ),
          ],
        ),
      ),
    );
  }
}
