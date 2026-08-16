import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:diacare/provider/authProvider.dart';

class Splashscreen extends ConsumerStatefulWidget {
  const Splashscreen({super.key});

  @override
  ConsumerState<Splashscreen> createState() => _SplashscreenState();
}

class _SplashscreenState extends ConsumerState<Splashscreen> {
  @override
  void initState() {
    super.initState();
    _initApp();
  }

  Future<void> _initApp() async {
    final startTime = DateTime.now();
    try {
      await ref.read(authProvider.notifier).initialized.timeout(
        const Duration(seconds: 5),
        onTimeout: () {
          debugPrint("Splashscreen auth init timed out after 5s");
        },
      );
    } catch (e) {
      debugPrint("Splashscreen init error: $e");
    }

    final elapsedMs = DateTime.now().difference(startTime).inMilliseconds;
    final remainingMs = 1500 - elapsedMs;
    if (remainingMs > 0) {
      await Future.delayed(Duration(milliseconds: remainingMs));
    }

    if (!mounted) return;

    try {
      final isAuthenticated = ref.read(authProvider.notifier).isAuthenticated;
      Navigator.pushReplacementNamed(
        context,
        isAuthenticated ? '/Dashboard' : '/Login',
      );
    } catch (e) {
      debugPrint("Splashscreen navigation error: $e");
      if (mounted) {
        Navigator.pushReplacementNamed(context, '/Login');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF4CAF50), Color(0xFF8BC34A)],
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
          ),
        ),
        child: const Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.health_and_safety, size: 180, color: Colors.white),
            SizedBox(height: 30),
            Text(
              'DiaCare',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 42,
              ),
            ),
            SizedBox(height: 20),
            CircularProgressIndicator(
              color: Colors.white,
            ),
          ],
        ),
      ),
    );
  }
}
