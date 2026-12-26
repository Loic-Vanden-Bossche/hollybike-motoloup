/*
  Hollybike Mobile Flutter application
  Made by enzoSoa (Enzo SOARES) and Loïc Vanden Bossche
*/
import 'package:material_ui/material_ui.dart';

class ContentShrinkBottomModal extends StatefulWidget {
  final Widget modalContent;
  final Widget child;
  final bool enableDrag;
  final bool sideBySide;
  final bool modalOpened;
  final Color backgroundColor;
  final bool showAppBar;
  final double appBarOpacity;
  final String? positionLabel;
  final void Function(bool opened)? onStatusChanged;

  const ContentShrinkBottomModal({
    super.key,
    required this.modalContent,
    required this.child,
    required this.modalOpened,
    this.onStatusChanged,
    this.enableDrag = true,
    this.sideBySide = false,
    this.backgroundColor = Colors.black,
    this.showAppBar = true,
    this.appBarOpacity = 1,
    this.positionLabel,
  });

  @override
  State<ContentShrinkBottomModal> createState() =>
      _ContentShrinkBottomModalState();
}

class _ContentShrinkBottomModalState extends State<ContentShrinkBottomModal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );
  late final CurvedAnimation _animation = CurvedAnimation(
    parent: _controller,
    curve: Curves.fastOutSlowIn,
  );

  // Key to measure content's natural height for drag calculations.
  final GlobalKey _contentKey = GlobalKey();

  // Start loading once we commit to opening the sheet. Keep the gallery
  // locked until the panel has fully disappeared.
  bool _modalOpened = false;

  // Returns the content's natural (unclipped) height for drag-to-fraction maths.
  // SizeTransition lays out the child at full natural size even when sizeFactor < 1,
  // so this is always accurate after the first frame.
  double get _contentNaturalHeight {
    final box = _contentKey.currentContext?.findRenderObject() as RenderBox?;
    final h = box?.size.height ?? 0.0;
    return h > 0.0 ? h : 400.0;
  }

  @override
  void initState() {
    super.initState();
    _controller.addStatusListener(_onAnimationStatusChanged);
  }

  @override
  void dispose() {
    _controller.removeStatusListener(_onAnimationStatusChanged);
    _animation.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant ContentShrinkBottomModal oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Respond to programmatic open/close from the parent (e.g. image deleted).
    if (widget.modalOpened != oldWidget.modalOpened &&
        _modalOpened != widget.modalOpened) {
      if (widget.modalOpened) {
        _openModal();
      } else {
        _closeModal();
      }
    }
  }

  void _onAnimationStatusChanged(AnimationStatus status) {
    final isNowOpen = status == AnimationStatus.completed;
    final isNowClosed = status == AnimationStatus.dismissed;
    if (!isNowOpen && !isNowClosed) return;
    _setOpened(isNowOpen);
  }

  void _setOpened(bool opened) {
    if (_modalOpened == opened) return;
    setState(() => _modalOpened = opened);
    widget.onStatusChanged?.call(opened);
  }

  void _openModal() {
    _setOpened(true);
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  void _closeModal() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 0;
    } else {
      _controller.reverse();
    }
  }

  // ── Drag handlers ───────────────────────────────────────────────────────────

  void _onVerticalDragUpdate(DragUpdateDetails details) {
    // Convert pixel delta to a 0–1 fraction of natural content height.
    final contentH = _contentNaturalHeight;
    _controller.value = (_controller.value - details.delta.dy / contentH).clamp(
      0.0,
      1.0,
    );
  }

  void _onVerticalDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (velocity > 10) {
      _closeModal();
    } else if (velocity < -10) {
      _openModal();
    } else if (_controller.value > 0.5) {
      _openModal();
    } else {
      _closeModal();
    }
  }

  void _onTapImage() => _closeModal();

  void _onPopInvokedWithResult(bool didPop, Object? result) {
    if (!didPop) _closeModal();
  }

  // ── Build ────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: true,
      extendBody: true,
      appBar: widget.showAppBar
          ? AppBar(
              backgroundColor: Colors.transparent,
              foregroundColor: Colors.white,
              centerTitle: true,
              flexibleSpace: Opacity(
                opacity: widget.appBarOpacity.clamp(0, 1),
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black87,
                        Colors.black54,
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
              title: widget.positionLabel == null
                  ? null
                  : Opacity(
                      opacity: widget.appBarOpacity.clamp(0, 1),
                      child: Text(
                        widget.positionLabel!,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                    ),
              elevation: 0,
              automaticallyImplyLeading: false,
              leading: _buildLeading(widget.appBarOpacity.clamp(0.0, 1.0)),
              actions: _buildActions(widget.appBarOpacity.clamp(0.0, 1.0)),
            )
          : null,
      body: GestureDetector(
        onVerticalDragUpdate: widget.enableDrag ? _onVerticalDragUpdate : null,
        onVerticalDragEnd: widget.enableDrag ? _onVerticalDragEnd : null,
        child: Container(
          color: widget.backgroundColor,
          height: MediaQuery.of(context).size.height,
          child: Column(
            children: [
              // Keep the entire photo clear of the toolbar when inspecting it.
              if (widget.showAppBar)
                SizeTransition(
                  sizeFactor: _animation,
                  child: SizedBox(
                    height:
                        kToolbarHeight + MediaQuery.viewPaddingOf(context).top,
                  ),
                ),
              Expanded(
                child: Flex(
                  direction: widget.sideBySide
                      ? Axis.horizontal
                      : Axis.vertical,
                  children: [
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _modalOpened ? _onTapImage : null,
                        child: IgnorePointer(
                          ignoring: _modalOpened,
                          child: widget.child,
                        ),
                      ),
                    ),
                    SizeTransition(
                      axis: widget.sideBySide ? Axis.horizontal : Axis.vertical,
                      sizeFactor: _animation,
                      alignment: Alignment.topLeft,
                      child: PopScope(
                        canPop: !_modalOpened,
                        onPopInvokedWithResult: _onPopInvokedWithResult,
                        child: ExcludeSemantics(
                          excluding: !_modalOpened,
                          child: IgnorePointer(
                            ignoring: !_modalOpened,
                            child: KeyedSubtree(
                              key: _contentKey,
                              child: widget.modalContent,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── AppBar helpers ───────────────────────────────────────────────────────────

  Widget? _buildLeading(double opacity) {
    if (!Navigator.of(context).canPop()) {
      return null;
    }
    return IgnorePointer(
      ignoring: opacity <= 0.01,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        opacity: opacity,
        child: BackButton(onPressed: () => Navigator.of(context).maybePop()),
      ),
    );
  }

  List<Widget>? _buildActions(double opacity) {
    if (_modalOpened || !widget.enableDrag) {
      return null;
    }
    return [
      IgnorePointer(
        ignoring: opacity <= 0.01,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
          opacity: opacity,
          child: IconButton(
            tooltip: 'Détails de la photo',
            onPressed: _openModal,
            icon: const Icon(Icons.info_outline_rounded),
          ),
        ),
      ),
    ];
  }
}
