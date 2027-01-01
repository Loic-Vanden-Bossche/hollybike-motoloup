/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'dart:async';
import 'dart:ui';

import 'package:material_ui/material_ui.dart';

class TopBarSearchInput extends StatefulWidget {
  final String? defaultValue;
  final String hint;
  final double inset;
  final FocusNode? focusNode;
  final void Function(String) onSearchRequested;

  const TopBarSearchInput({
    super.key,
    required this.onSearchRequested,
    this.focusNode,
    this.defaultValue,
    this.hint = 'Rechercher',
    this.inset = 16,
  });

  @override
  State<TopBarSearchInput> createState() => _TopBarSearchInputState();
}

class _TopBarSearchInputState extends State<TopBarSearchInput> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  Timer? _changeDebounce;
  bool _hasValue = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Material(
      type: MaterialType.transparency,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: widget.inset),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(50),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
            child: Container(
              height: 48,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(50),
                color: scheme.primaryContainer.withValues(alpha: 0.94),
                border: Border.all(
                  color: scheme.onPrimary.withValues(alpha: 0.15),
                  width: 1,
                ),
              ),
              child: TextFormField(
                focusNode: _focusNode,
                textInputAction: TextInputAction.search,
                textAlignVertical: TextAlignVertical.center,
                style: Theme.of(context).textTheme.titleSmall
                    ?.copyWith(color: scheme.onPrimary.withValues(alpha: 0.86)),
                onEditingComplete: _handleEditingCompletion,
                onTapOutside: _handleOutsideTap,
                onChanged: _handleChange,
                decoration: InputDecoration(
                  hintText: widget.hint,
                  hintStyle: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(color: scheme.onPrimaryContainer),
                  contentPadding: const EdgeInsets.only(right: 10),
                  isDense: true,
                  prefixIcon: Icon(
                    Icons.search,
                    color: scheme.secondary,
                    size: 20,
                  ),
                  suffixIcon: _hasValue
                      ? IconButton(
                          tooltip: 'Effacer la recherche',
                          icon: Icon(
                            Icons.close_rounded,
                            color: scheme.onPrimaryContainer,
                            size: 20,
                          ),
                          splashRadius: 16,
                          onPressed: _handleClear,
                        )
                      : null,
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(50),
                    borderSide: BorderSide(color: scheme.secondary, width: 1.5),
                  ),
                  filled: false,
                  enabledBorder: InputBorder.none,
                  border: InputBorder.none,
                ),
                controller: _controller,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.defaultValue);
    _focusNode = widget.focusNode ?? FocusNode();
    _hasValue = _controller.text.trim().isNotEmpty;
    _controller.addListener(_handleControllerUpdate);
  }

  @override
  void didUpdateWidget(covariant TopBarSearchInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.defaultValue == widget.defaultValue) return;
    final nextValue = widget.defaultValue ?? '';
    if (_controller.text == nextValue) return;
    _stopActiveDebounce();
    _controller.value = TextEditingValue(
      text: nextValue,
      selection: TextSelection.collapsed(offset: nextValue.length),
    );
  }

  @override
  void dispose() {
    _controller.removeListener(_handleControllerUpdate);
    _changeDebounce?.cancel();
    _controller.dispose();
    if (widget.focusNode == null) _focusNode.dispose();
    super.dispose();
  }

  void _requestSearch() {
    final text = _controller.text.trim();
    widget.onSearchRequested(text);
  }

  void _stopActiveDebounce() {
    if (_changeDebounce == null || !_changeDebounce!.isActive) return;
    _changeDebounce?.cancel();
  }

  void _handleEditingCompletion() {
    _stopActiveDebounce();
    _requestSearch();
    _focusNode.unfocus();
  }

  void _handleOutsideTap(PointerDownEvent _) {
    if (_changeDebounce?.isActive ?? false) {
      _stopActiveDebounce();
      _requestSearch();
    }
    _focusNode.unfocus();
  }

  void _handleChange(String _) {
    _stopActiveDebounce();
    _changeDebounce = Timer(const Duration(milliseconds: 240), _requestSearch);
  }

  void _handleClear() {
    _stopActiveDebounce();
    _controller.clear();
    widget.onSearchRequested('');
    _focusNode.requestFocus();
  }

  void _handleControllerUpdate() {
    final hasValue = _controller.text.trim().isNotEmpty;
    if (!mounted || hasValue == _hasValue) return;
    setState(() => _hasValue = hasValue);
  }
}
