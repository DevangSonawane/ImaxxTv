import 'dart:math';

import 'package:flutter/material.dart';

import '../../../core/auth/session.dart';
import '../../../theme/app_theme.dart';
import '../tv_theme.dart';

/// TV side of "sign in with your phone": shows a code the user approves on the
/// phone app (Account → "Sign in on TV", which calls POST /auth/tv/approve).
///
/// TODO(api): the backend still needs the TV half of the flow:
///   POST /auth/tv/code          → { code, expiresIn, pollInterval }
///   GET  /auth/tv/code/{code}   → pending | approved (+ tokens) | expired
/// Until then this page shows a locally generated placeholder code.
class TvSignInPage extends StatefulWidget {
  const TvSignInPage({super.key});
  @override
  State<TvSignInPage> createState() => _TvSignInPageState();
}

class _TvSignInPageState extends State<TvSignInPage> {
  late final String _code = List.generate(6, (_) => 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'[Random().nextInt(32)]).join();

  @override
  Widget build(BuildContext context) {
    final user = session.user;
    return Padding(
      padding: const EdgeInsets.fromLTRB(TvSize.safeX, 40, TvSize.safeX, TvSize.safeY),
      child: Focus(
        autofocus: true,
        child: user != null
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Account', style: TvText.h1),
                  const SizedBox(height: 24),
                  Text('Signed in as ${user.name ?? user.email ?? user.phone ?? 'you'}', style: TvText.h2),
                ],
              )
            : Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text('Sign in with your phone', style: TvText.display.copyWith(fontSize: 56)),
                        const SizedBox(height: 32),
                        Text('1.  Open the IMAXX app on your phone', style: TvText.h2),
                        const SizedBox(height: 16),
                        Text('2.  Go to Account → Sign in on TV', style: TvText.h2),
                        const SizedBox(height: 16),
                        Text('3.  Enter this code', style: TvText.h2),
                        const SizedBox(height: 40),
                        Row(
                          children: [
                            for (final c in _code.split(''))
                              Container(
                                width: 96,
                                height: 120,
                                margin: const EdgeInsets.only(right: 16),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: AppColors.surface,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: AppColors.gold, width: 3),
                                ),
                                child: Text(c, style: TvText.display.copyWith(color: AppColors.gold)),
                              ),
                          ],
                        ),
                        const SizedBox(height: 32),
                        Text('Placeholder code — waiting for the TV sign-in API.', style: TvText.caption),
                      ],
                    ),
                  ),
                  Image.asset('assets/brand/logo.png', width: 420),
                ],
              ),
      ),
    );
  }
}
