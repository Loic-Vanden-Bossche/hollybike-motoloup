import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:hollybike/auth/bloc/auth_bloc.dart';
import 'package:hollybike/auth/types/auth_session.dart';
import 'package:hollybike/profile/bloc/profile_bloc/profile_bloc.dart';
import 'package:hollybike/journey/roadbook/roadbook_screen.dart';
import 'package:hollybike/shared/http/auth_interceptor.dart';
import 'package:hollybike/shared/http/dio_client.dart';
import 'package:hollybike/image/widgets/image_picker/image_picker_modal.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

class ClubStudio extends StatefulWidget {
  final AuthSession session;
  const ClubStudio._(this.session);

  static Future<void> open(BuildContext context) async {
    final session = context.read<AuthBloc>().state.authSession;
    if (session == null) return;
    await Navigator.of(context)
        .push<void>(MaterialPageRoute(builder: (_) => ClubStudio._(session)));
  }

  @override
  State<ClubStudio> createState() => _ClubStudioState();
}

class _ClubStudioState extends State<ClubStudio> {
  static const origin = 'https://appassets.androidplatform.net';
  static const url =
      '$origin/assets/flutter_assets/assets/ride_map/club_brand.html';
  final cancel = CancelToken();
  InAppWebViewController? web;
  bool ready = false, failed = false;
  late final DioClient client = context.read<DioClient>();
  Timer? timer;
  int? club;
  Map? contact;

  @override
  void initState() {
    super.initState();
    timer = Timer(const Duration(seconds: 12), fail);
  }

  void fail() {
    if (mounted && !ready) setState(() => failed = true);
  }

  @override
  void dispose() {
    timer?.cancel();
    cancel.cancel();
    super.dispose();
  }

  Future<bool> active() async =>
      !cancel.isCancelled &&
      (await client.authPersistence?.currentSession)?.key ==
          widget.session.key &&
      mounted;

  Future<dynamic> handle(JavaScriptHandlerFunctionData call) async {
    if (!mounted ||
        !call.isMainFrame ||
        call.requestUrl.toString() != url ||
        call.args.isEmpty) {
      return null;
    }
    final action = call.args.first;
    final data = call.args.length > 1 ? call.args[1] : null;
    if (action == 'close') {
      Navigator.of(context).pop();
      return null;
    }
    const denied = {'status': 403};
    try {
      if (!await active()) return denied;
      final options = Options(
        extra: {AuthInterceptor.sessionKey: widget.session.key},
        receiveTimeout: const Duration(seconds: 20),
      );
      switch (action) {
        case 'read':
          final result = await client.dio.get<Map<String, dynamic>>(
            '/associations/me/branding',
            options: options,
            cancelToken: cancel,
          );
          if (!await active()) return denied;
          club = result.data?['id'] as int?;
          contact = result.data?['brand'] as Map?;
          return result.data;
        case 'save':
          if (club == null || data is! Map) return denied;
          final result = await client.dio.patch(
            '/associations/$club/branding',
            data: data,
            options: options,
            cancelToken: cancel,
          );
          if (!await active() || !mounted) return denied;
          contact = data;
          final bloc = context.read<ProfileBloc>();
          unawaited(refresh(bloc));
          return result.data;
        case 'pick':
          if (!mounted || ModalRoute.isCurrentOf(context) != true) return null;
          final file = await pickPhoto(context, purpose: PhotoPurpose.club);
          if (file == null) return null;
          if (await file.length() > 10485760 || !await active()) {
            return {'error': true};
          }
          final bytes = await file.readAsBytes();
          final mime = switch (bytes.first) {
            0xff => 'jpeg',
            0x89 => 'png',
            0x52 => 'webp',
            _ => null,
          };
          if (mime == null || !await active()) return {'error': true};
          return 'data:image/$mime;base64,${base64Encode(bytes)}';
        case 'places':
          if (mounted) {
            await RoadbookScreen.clubMap(context);
          }
          return true;
        case 'contact':
          final value = contact?[data];
          if (value is! String || value.isEmpty) return null;
          if (data == 'email') {
            return await launchUrl(
              Uri(scheme: 'mailto', path: value),
              mode: LaunchMode.externalApplication,
            );
          }
          final site = Uri.tryParse(value);
          if (data == 'website' &&
              site != null &&
              site.scheme == 'https' &&
              site.host.isNotEmpty) {
            return await launchUrl(site, mode: LaunchMode.externalApplication);
          }
      }
    } on DioException catch (e) {
      return {'status': e.response?.statusCode};
    } catch (_) {
      return {'error': true};
    }
    return null;
  }

  Future<void> refresh(ProfileBloc bloc) async {
    try {
      final profile = await bloc.profileRepository.getProfile(
        widget.session,
        isForce: true,
      );
      if (!bloc.isClosed) {
        bloc.add(
          ProfileLoadSuccessEvent(session: widget.session, profile: profile),
        );
      }
    } catch (_) {
      if (!bloc.isClosed &&
          bloc.state.currentSession?.key == widget.session.key) {
        bloc.profileRepository.invalidateCurrentProfile();
      }
    }
  }

  @override
  Widget build(BuildContext context) => BlocListener<AuthBloc, AuthState>(
    listenWhen: (_, state) => state.authSession?.key != widget.session.key,
    listener: (context, _) => Navigator.of(context).pop(),
    child: PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (popped) return;
        if (!ready || failed) {
          Navigator.of(context).pop();
          return;
        }
        web?.evaluateJavascript(source: 'window.clubBack()');
      },
      child: Scaffold(
        body: SafeArea(
          child: failed
              ? Center(
                  child: TextButton.icon(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.arrow_back),
                    label: const Text('Club indisponible · Retour'),
                  ),
                )
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    InAppWebView(
                      initialUrlRequest: URLRequest(url: WebUri(url)),
                      initialSettings: InAppWebViewSettings(
                        webViewAssetLoader: WebViewAssetLoader(
                          pathHandlers: [AssetsPathHandler(path: '/assets/')],
                        ),
                        javaScriptBridgeOriginAllowList: {origin},
                        javaScriptBridgeForMainFrameOnly: true,
                        javaScriptHandlersForMainFrameOnly: true,
                        javaScriptHandlersOriginAllowList: {
                          r'^https://appassets\.androidplatform\.net/?$',
                        },
                        allowFileAccess: false,
                        allowContentAccess: false,
                        useShouldOverrideUrlLoading: true,
                      ),
                      onWebViewCreated: (controller) {
                        web = controller;
                        controller.addJavaScriptHandler(
                          handlerName: 'clubBrand',
                          callback: handle,
                        );
                      },
                      shouldOverrideUrlLoading: (_, action) async =>
                          action.request.url.toString() == url
                          ? NavigationActionPolicy.ALLOW
                          : NavigationActionPolicy.CANCEL,
                      onReceivedError: (_, request, error) {
                        if (request.isForMainFrame == true) fail();
                      },
                      onLoadStop: (controller, uri) async {
                        if (!mounted ||
                            ready ||
                            failed ||
                            uri.toString() != url) {
                          return;
                        }
                        final day =
                            Theme.of(context).brightness == Brightness.light;
                        try {
                          final ok = await controller.evaluateJavascript(
                            source:
                                'openClubStudio({day:$day,mobile:true,edit:false})',
                          );
                          if (ok != true) return fail();
                          timer?.cancel();
                          if (mounted) setState(() => ready = true);
                        } catch (_) {
                          fail();
                        }
                      },
                    ),
                    if (!ready)
                      const Center(child: CircularProgressIndicator()),
                  ],
                ),
        ),
      ),
    ),
  );
}
