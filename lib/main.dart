import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

const _background = Color(0xFF0B0D12);
const _surface = Color(0xFF14171E);
const _muted = Color(0xFF9BA3B4);
const _accent = Color(0xFFC6F36A);
const _fiverrUrl = 'https://www.fiverr.com/';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final config = PortfolioFirebaseConfig.fromEnvironment();

  if (!config.isConfigured) {
    runApp(const PortfolioApp(firebaseReady: false));
    return;
  }

  try {
    await Firebase.initializeApp(options: config.options);
    runApp(const PortfolioApp(firebaseReady: true));
  } catch (error) {
    runApp(FirebaseStartupErrorApp(error: error));
  }
}

class PortfolioFirebaseConfig {
  const PortfolioFirebaseConfig({
    required this.apiKey,
    required this.appId,
    required this.messagingSenderId,
    required this.projectId,
    required this.authDomain,
    required this.functionsRegion,
  });

  final String apiKey;
  final String appId;
  final String messagingSenderId;
  final String projectId;
  final String authDomain;
  final String functionsRegion;

  factory PortfolioFirebaseConfig.fromEnvironment() {
    return const PortfolioFirebaseConfig(
      apiKey: String.fromEnvironment('FIREBASE_API_KEY'),
      appId: String.fromEnvironment('FIREBASE_APP_ID'),
      messagingSenderId: String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID'),
      projectId: String.fromEnvironment('FIREBASE_PROJECT_ID'),
      authDomain: String.fromEnvironment('FIREBASE_AUTH_DOMAIN'),
      functionsRegion: String.fromEnvironment(
        'FIREBASE_FUNCTIONS_REGION',
        defaultValue: 'us-central1',
      ),
    );
  }

  bool get isConfigured =>
      apiKey.isNotEmpty &&
      appId.isNotEmpty &&
      messagingSenderId.isNotEmpty &&
      projectId.isNotEmpty &&
      authDomain.isNotEmpty;

  FirebaseOptions get options => FirebaseOptions(
    apiKey: apiKey,
    appId: appId,
    messagingSenderId: messagingSenderId,
    projectId: projectId,
    authDomain: authDomain,
  );
}

class PortfolioApp extends StatelessWidget {
  const PortfolioApp({super.key, required this.firebaseReady});

  final bool firebaseReady;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Hanington | Flutter & Mobile Developer',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: _background,
        colorScheme: const ColorScheme.dark(
          primary: _accent,
          surface: _surface,
          onPrimary: _background,
        ),
        fontFamily: 'Arial',
        useMaterial3: true,
      ),
      home: PortfolioPage(firebaseReady: firebaseReady),
    );
  }
}

class FirebaseStartupErrorApp extends StatelessWidget {
  const FirebaseStartupErrorApp({super.key, required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Portfolio setup error',
      theme: ThemeData.dark(),
      home: Scaffold(
        backgroundColor: _background,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.error_outline, color: _accent, size: 36),
                  const SizedBox(height: 20),
                  const Text(
                    'Could not connect to Firebase',
                    style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  Text('$error', style: const TextStyle(color: _muted)),
                  const SizedBox(height: 12),
                  const Text(
                    'Check the Firebase configuration values used to build this site.',
                    style: TextStyle(color: _muted),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class PortfolioPage extends StatefulWidget {
  const PortfolioPage({super.key, required this.firebaseReady});

  final bool firebaseReady;

  @override
  State<PortfolioPage> createState() => _PortfolioPageState();
}

class _PortfolioPageState extends State<PortfolioPage> {
  final _portfolioKey = GlobalKey();
  final _skillsKey = GlobalKey();
  final _contactKey = GlobalKey();
  bool _isAdmin = false;
  bool _uploading = false;
  String? _uploadError;

  @override
  void initState() {
    super.initState();
    if (widget.firebaseReady) {
      FirebaseAuth.instance.authStateChanges().listen(_updateAdminStatus);
    }
  }

  Future<void> _updateAdminStatus(User? user) async {
    if (user == null) {
      if (mounted) setState(() => _isAdmin = false);
      return;
    }
    try {
      final token = await user.getIdTokenResult(true);
      if (mounted) {
        setState(() => _isAdmin = token.claims?['portfolioAdmin'] == true);
      }
    } on FirebaseAuthException catch (error) {
      if (mounted) {
        setState(() => _isAdmin = false);
        _showMessage(
          'Could not verify admin access: ${error.message ?? error.code}',
        );
      }
    }
  }

  void _scrollTo(GlobalKey key) {
    final target = key.currentContext;
    if (target != null) {
      Scrollable.ensureVisible(
        target,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeInOut,
      );
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _showLogin() async {
    if (!widget.firebaseReady) {
      _showMessage('Connect Firebase before signing in as an administrator.');
      return;
    }
    final credentials = await showDialog<_LoginCredentials>(
      context: context,
      builder: (context) => const AdminLoginDialog(),
    );
    if (credentials == null) return;

    try {
      final result = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: credentials.email,
        password: credentials.password,
      );
      final token = await result.user!.getIdTokenResult(true);
      if (token.claims?['portfolioAdmin'] != true) {
        await FirebaseAuth.instance.signOut();
        _showMessage(
          'This account does not have portfolio administrator access.',
        );
        return;
      }
      if (mounted) setState(() => _isAdmin = true);
    } on FirebaseAuthException catch (error) {
      _showMessage(error.message ?? 'Sign in failed (${error.code}).');
    }
  }

  Future<void> _signOut() async {
    try {
      await FirebaseAuth.instance.signOut();
      if (mounted) setState(() => _isAdmin = false);
    } on FirebaseAuthException catch (error) {
      _showMessage(error.message ?? 'Sign out failed (${error.code}).');
    }
  }

  Future<void> _showUploadDialog() async {
    if (!_isAdmin) {
      _showMessage(
        'Sign in with the portfolio administrator account to upload media.',
      );
      return;
    }

    final draft = await showDialog<UploadDraft>(
      context: context,
      builder: (context) => const UploadProjectDialog(),
    );
    if (draft == null) return;
    setState(() {
      _uploading = true;
      _uploadError = null;
    });

    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        throw StateError('Sign in again before uploading a project.');
      }
      final idToken = await user.getIdToken();
      if (idToken == null) {
        throw StateError(
          'Could not verify the administrator account. Sign in again.',
        );
      }

      final config = PortfolioFirebaseConfig.fromEnvironment();
      final signingUri = Uri.https(
        '${config.functionsRegion}-${config.projectId}.cloudfunctions.net',
        '/signPortfolioUpload',
      );
      final signingResponse = await http.post(
        signingUri,
        headers: {
          'Authorization': 'Bearer $idToken',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({'mediaType': draft.mediaType}),
      );
      if (signingResponse.statusCode != 200) {
        throw StateError(
          'Could not authorize the Cloudinary upload '
          '(${signingResponse.statusCode}): ${signingResponse.body}',
        );
      }

      final signingData = jsonDecode(signingResponse.body);
      if (signingData is! Map<String, dynamic>) {
        throw const FormatException(
          'The upload authorization response is invalid.',
        );
      }
      final cloudName = signingData['cloudName'];
      final apiKey = signingData['apiKey'];
      final timestamp = signingData['timestamp'];
      final signature = signingData['signature'];
      final folder = signingData['folder'];
      final publicId = signingData['publicId'];
      final uploadPreset = signingData['uploadPreset'];
      if (cloudName is! String ||
          apiKey is! String ||
          timestamp is! int ||
          signature is! String ||
          folder is! String ||
          publicId is! String ||
          uploadPreset is! String) {
        throw const FormatException(
          'The upload authorization response is incomplete.',
        );
      }

      final uploadUri = Uri.https(
        'api.cloudinary.com',
        '/v1_1/$cloudName/${draft.mediaType}/upload',
      );
      final uploadRequest = http.MultipartRequest('POST', uploadUri)
        ..fields.addAll({
          'api_key': apiKey,
          'timestamp': '$timestamp',
          'signature': signature,
          'folder': folder,
          'public_id': publicId,
          'upload_preset': uploadPreset,
          'overwrite': 'false',
        })
        ..files.add(
          http.MultipartFile.fromBytes(
            'file',
            draft.bytes,
            filename: draft.fileName,
          ),
        );
      final uploadStream = await uploadRequest.send();
      final uploadResponse = await http.Response.fromStream(uploadStream);
      if (uploadResponse.statusCode < 200 || uploadResponse.statusCode >= 300) {
        throw StateError(
          'Cloudinary upload failed (${uploadResponse.statusCode}): ${uploadResponse.body}',
        );
      }
      final cloudinaryData = jsonDecode(uploadResponse.body);
      if (cloudinaryData is! Map<String, dynamic> ||
          cloudinaryData['secure_url'] is! String) {
        throw const FormatException(
          'Cloudinary returned an invalid media URL.',
        );
      }
      final mediaUrl = cloudinaryData['secure_url'] as String;

      await FirebaseFirestore.instance.collection('portfolioProjects').add({
        'title': draft.title,
        'description': draft.description,
        'stack': draft.stack,
        'mediaUrl': mediaUrl,
        'mediaType': draft.mediaType,
        'fileName': draft.fileName,
        'cloudinaryPublicId': publicId,
        'createdAt': FieldValue.serverTimestamp(),
      });
      _showMessage('Project added to your portfolio.');
    } catch (error) {
      setState(() => _uploadError = '$error');
      _showMessage('Upload failed: $error');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 980;
    return Scaffold(
      body: SelectionArea(
        child: SingleChildScrollView(
          child: Column(
            children: [
              _NavigationBar(
                compact: compact,
                isAdmin: _isAdmin,
                onPortfolio: () => _scrollTo(_portfolioKey),
                onSkills: () => _scrollTo(_skillsKey),
                onContact: () => _scrollTo(_contactKey),
                onAdmin: _isAdmin ? _signOut : _showLogin,
              ),
              _HeroSection(
                compact: compact,
                onWork: () => _scrollTo(_portfolioKey),
                onHire: _openFiverr,
              ),
              Container(
                key: _portfolioKey,
                child: _PortfolioSection(
                  firebaseReady: widget.firebaseReady,
                  isAdmin: _isAdmin,
                  uploading: _uploading,
                  uploadError: _uploadError,
                  onUpload: _showUploadDialog,
                ),
              ),
              Container(
                key: _skillsKey,
                child: _SkillsSection(compact: compact),
              ),
              Container(
                key: _contactKey,
                child: _ContactSection(onHire: _openFiverr),
              ),
              const _Footer(),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openFiverr() async {
    final uri = Uri.parse(_fiverrUrl);
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      _showMessage('Could not open Fiverr. Visit $_fiverrUrl');
    }
  }
}

class _NavigationBar extends StatelessWidget {
  const _NavigationBar({
    required this.compact,
    required this.isAdmin,
    required this.onPortfolio,
    required this.onSkills,
    required this.onContact,
    required this.onAdmin,
  });

  final bool compact;
  final bool isAdmin;
  final VoidCallback onPortfolio;
  final VoidCallback onSkills;
  final VoidCallback onContact;
  final VoidCallback onAdmin;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1160),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 22 : 36,
            vertical: 22,
          ),
          child: Row(
            children: [
              const _BrandMark(),
              const Spacer(),
              if (!compact) ...[
                _NavLink(label: 'Work', onPressed: onPortfolio),
                _NavLink(label: 'Expertise', onPressed: onSkills),
                _NavLink(label: 'Contact', onPressed: onContact),
                const SizedBox(width: 20),
              ],
              OutlinedButton.icon(
                onPressed: onAdmin,
                icon: Icon(
                  isAdmin ? Icons.logout_rounded : Icons.lock_outline_rounded,
                  size: 16,
                ),
                label: Text(isAdmin ? 'Sign out' : 'Admin'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _muted,
                  side: const BorderSide(color: Color(0xFF30343D)),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 15,
                    vertical: 12,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark();

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: [
        Text(
          'H.',
          style: TextStyle(
            color: _accent,
            fontSize: 27,
            fontWeight: FontWeight.w800,
          ),
        ),
        SizedBox(width: 10),
        Text(
          'HANINGTON',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            letterSpacing: 2,
          ),
        ),
      ],
    );
  }
}

class _NavLink extends StatelessWidget {
  const _NavLink({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      child: Text(label, style: const TextStyle(color: _muted)),
    );
  }
}

class _HeroSection extends StatelessWidget {
  const _HeroSection({
    required this.compact,
    required this.onWork,
    required this.onHire,
  });

  final bool compact;
  final VoidCallback onWork;
  final VoidCallback onHire;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1160),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            compact ? 22 : 36,
            64,
            compact ? 22 : 36,
            100,
          ),
          child: compact
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _HeroCopy(onWork: onWork, onHire: onHire),
                    const SizedBox(height: 60),
                    const _DevicePreview(),
                  ],
                )
              : Row(
                  children: [
                    Expanded(
                      flex: 11,
                      child: _HeroCopy(onWork: onWork, onHire: onHire),
                    ),
                    const SizedBox(width: 50),
                    const Expanded(flex: 9, child: _DevicePreview()),
                  ],
                ),
        ),
      ),
    );
  }
}

class _HeroCopy extends StatelessWidget {
  const _HeroCopy({required this.onWork, required this.onHire});

  final VoidCallback onWork;
  final VoidCallback onHire;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Eyebrow(label: 'FLUTTER DEVELOPER  ·  MOBILE & BACKEND'),
        const SizedBox(height: 28),
        const Text.rich(
          TextSpan(
            children: [
              TextSpan(text: 'Mobile apps, '),
              TextSpan(
                text: 'built to\nfeel effortless.',
                style: TextStyle(color: _accent),
              ),
            ],
          ),
          style: TextStyle(
            fontSize: 62,
            height: 1.08,
            fontWeight: FontWeight.w700,
            letterSpacing: -2.7,
          ),
        ),
        const SizedBox(height: 23),
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 530),
          child: Text(
            'Hi, I’m Hanington. I build high-performance Flutter apps and reliable backends with Python and Firebase.',
            style: TextStyle(color: _muted, fontSize: 17, height: 1.75),
          ),
        ),
        const SizedBox(height: 34),
        Wrap(
          spacing: 14,
          runSpacing: 12,
          children: [
            FilledButton.icon(
              onPressed: onHire,
              icon: const Icon(Icons.north_east_rounded, size: 17),
              label: const Text('Hire me on Fiverr'),
              style: FilledButton.styleFrom(
                backgroundColor: _accent,
                foregroundColor: _background,
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 18,
                ),
              ),
            ),
            OutlinedButton(
              onPressed: onWork,
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Color(0xFF30343D)),
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 18,
                ),
              ),
              child: const Text('Explore my work'),
            ),
          ],
        ),
        const SizedBox(height: 32),
        const Row(
          children: [
            Icon(Icons.circle, color: _accent, size: 9),
            SizedBox(width: 10),
            Text(
              'Available for select projects',
              style: TextStyle(color: _muted, fontSize: 13),
            ),
          ],
        ),
      ],
    );
  }
}

class _DevicePreview extends StatelessWidget {
  const _DevicePreview();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 440),
        height: 400,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF202A1B), Color(0xFF10151A), Color(0xFF12131A)],
          ),
          border: Border.all(color: const Color(0xFF343C2F)),
        ),
        child: Stack(
          children: [
            Positioned(
              top: 24,
              left: 24,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF202B1D),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.auto_awesome, color: _accent, size: 14),
                    SizedBox(width: 7),
                    Text(
                      'BUILT FOR REAL LIFE',
                      style: TextStyle(fontSize: 10, letterSpacing: 1),
                    ),
                  ],
                ),
              ),
            ),
            Center(
              child: Container(
                width: 200,
                height: 360,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF07090D),
                  borderRadius: BorderRadius.circular(32),
                  border: Border.all(color: const Color(0xFF424750), width: 2),
                  boxShadow: const [
                    BoxShadow(
                      color: Colors.black54,
                      blurRadius: 34,
                      offset: Offset(0, 20),
                    ),
                  ],
                ),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(13, 20, 13, 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10151A),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('9:41', style: TextStyle(fontSize: 8)),
                          Icon(Icons.wifi, size: 10),
                        ],
                      ),
                      const SizedBox(height: 19),
                      const Text(
                        'Good morning,',
                        style: TextStyle(color: _muted, fontSize: 9),
                      ),
                      const Text(
                        'Alex 👋',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 15),
                      Container(
                        height: 92,
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color: const Color(0xFF202B1D),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'THIS MONTH',
                              style: TextStyle(
                                fontSize: 7,
                                color: _muted,
                                letterSpacing: 1,
                              ),
                            ),
                            Spacer(),
                            Text(
                              '\$2,840.00',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              '+12.8% from last month',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 7, color: _accent),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 13),
                      const Text(
                        'Recent activity',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 10,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const _ActivityRow(
                        icon: Icons.shopping_bag_outlined,
                        title: 'New order',
                        detail: 'Today, 10:42 AM',
                      ),
                      const SizedBox(height: 8),
                      const _ActivityRow(
                        icon: Icons.credit_card_rounded,
                        title: 'Payment received',
                        detail: 'Yesterday',
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 25,
              right: 24,
              child: Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: _accent,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(Icons.bolt_rounded, color: _background),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActivityRow extends StatelessWidget {
  const _ActivityRow({
    required this.icon,
    required this.title,
    required this.detail,
  });

  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: _surface,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 13, color: _accent),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 8,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                detail,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 7, color: _muted),
              ),
            ],
          ),
        ),
        const Text('\u2022', style: TextStyle(color: _accent)),
      ],
    );
  }
}

class _PortfolioSection extends StatelessWidget {
  const _PortfolioSection({
    required this.firebaseReady,
    required this.isAdmin,
    required this.uploading,
    required this.uploadError,
    required this.onUpload,
  });

  final bool firebaseReady;
  final bool isAdmin;
  final bool uploading;
  final String? uploadError;
  final VoidCallback onUpload;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 980;
    return Container(
      width: double.infinity,
      color: const Color(0xFF0F1218),
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 22 : 36,
        vertical: 92,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1088),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _Eyebrow(label: 'SELECTED PROJECTS'),
                        SizedBox(height: 17),
                        Text(
                          'Proof in every pixel.',
                          style: TextStyle(
                            fontSize: 36,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -1,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (isAdmin)
                    FilledButton.icon(
                      onPressed: uploading ? null : onUpload,
                      icon: uploading
                          ? const SizedBox(
                              height: 16,
                              width: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: _background,
                              ),
                            )
                          : const Icon(Icons.add, size: 18),
                      label: Text(uploading ? 'Uploading…' : 'Add project'),
                      style: FilledButton.styleFrom(
                        backgroundColor: _accent,
                        foregroundColor: _background,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              const Text(
                'Real interfaces and product demos—built to work beautifully, not just look good.',
                style: TextStyle(color: _muted, height: 1.6),
              ),
              if (uploadError != null) ...[
                const SizedBox(height: 18),
                _StatusMessage(
                  message: 'Last upload failed: $uploadError',
                  isError: true,
                ),
              ],
              if (!firebaseReady) ...[
                const SizedBox(height: 26),
                const _StatusMessage(
                  message: 'Portfolio media will appear here after Firebase is configured and projects are uploaded.',
                ),
              ] else ...[
                const SizedBox(height: 34),
                StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: FirebaseFirestore.instance
                      .collection('portfolioProjects')
                      .orderBy('createdAt', descending: true)
                      .snapshots(),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return _StatusMessage(
                        message:
                            'Could not load portfolio projects: ${snapshot.error}',
                        isError: true,
                      );
                    }
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(
                        child: Padding(
                          padding: EdgeInsets.all(48),
                          child: CircularProgressIndicator(color: _accent),
                        ),
                      );
                    }
                    final projects = snapshot.data?.docs ?? [];
                    if (projects.isEmpty) {
                      return _EmptyPortfolio(
                        isAdmin: isAdmin,
                        uploading: uploading,
                        onUpload: onUpload,
                      );
                    }
                    return LayoutBuilder(
                      builder: (context, constraints) {
                        final columns = constraints.maxWidth < 570 ? 1 : 2;
                        final width =
                            (constraints.maxWidth - (columns - 1) * 22) /
                            columns;
                        return Wrap(
                          spacing: 22,
                          runSpacing: 24,
                          children: [
                            for (final document in projects)
                              SizedBox(
                                width: width,
                                child: ProjectCard(
                                  project: PortfolioProject.fromDocument(
                                    document,
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    );
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class PortfolioProject {
  const PortfolioProject({
    required this.title,
    required this.description,
    required this.stack,
    required this.mediaUrl,
    required this.mediaType,
  });

  final String title;
  final String description;
  final List<String> stack;
  final String mediaUrl;
  final String mediaType;

  factory PortfolioProject.fromDocument(
    QueryDocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data();
    return PortfolioProject(
      title: data['title'] is String
          ? data['title'] as String
          : 'Untitled project',
      description: data['description'] is String
          ? data['description'] as String
          : '',
      stack: data['stack'] is List
          ? (data['stack'] as List).whereType<String>().toList()
          : const [],
      mediaUrl: data['mediaUrl'] is String ? data['mediaUrl'] as String : '',
      mediaType: data['mediaType'] is String
          ? data['mediaType'] as String
          : 'image',
    );
  }
}

class ProjectCard extends StatelessWidget {
  const ProjectCard({super.key, required this.project});

  final PortfolioProject project;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: _surface,
        border: Border.all(color: const Color(0xFF262A32)),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 1.75,
            child: project.mediaUrl.isEmpty
                ? const ColoredBox(
                    color: Color(0xFF191D25),
                    child: Center(
                      child: Icon(
                        Icons.image_not_supported_outlined,
                        color: _muted,
                      ),
                    ),
                  )
                : project.mediaType == 'video'
                ? _VideoPreview(url: project.mediaUrl)
                : Image.network(
                    project.mediaUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) =>
                        const ColoredBox(
                          color: Color(0xFF191D25),
                          child: Center(
                            child: Icon(
                              Icons.broken_image_outlined,
                              color: _muted,
                              size: 34,
                            ),
                          ),
                        ),
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  project.title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (project.description.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    project.description,
                    style: const TextStyle(color: _muted, height: 1.5),
                  ),
                ],
                if (project.stack.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final technology in project.stack)
                        _TechnologyTag(label: technology),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _VideoPreview extends StatefulWidget {
  const _VideoPreview({required this.url});

  final String url;

  @override
  State<_VideoPreview> createState() => _VideoPreviewState();
}

class _VideoPreviewState extends State<_VideoPreview> {
  late final VideoPlayerController _controller;
  late final Future<void> _initialization;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.url));
    _initialization = _controller.initialize();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _initialization,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const ColoredBox(
            color: Color(0xFF191D25),
            child: Center(
              child: Icon(Icons.videocam_off_outlined, color: _muted, size: 34),
            ),
          );
        }
        if (!snapshot.hasData && !_controller.value.isInitialized) {
          return const ColoredBox(
            color: Color(0xFF191D25),
            child: Center(child: CircularProgressIndicator(color: _accent)),
          );
        }
        return Stack(
          fit: StackFit.expand,
          children: [
            FittedBox(
              fit: BoxFit.cover,
              child: SizedBox(
                width: _controller.value.size.width,
                height: _controller.value.size.height,
                child: VideoPlayer(_controller),
              ),
            ),
            Center(
              child: IconButton.filled(
                onPressed: () {
                  if (_controller.value.isPlaying) {
                    _controller.pause();
                  } else {
                    _controller.play();
                  }
                  setState(() {});
                },
                icon: Icon(
                  _controller.value.isPlaying
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                ),
                style: IconButton.styleFrom(
                  backgroundColor: Colors.black.withValues(alpha: 0.65),
                  foregroundColor: _accent,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _EmptyPortfolio extends StatelessWidget {
  const _EmptyPortfolio({
    required this.isAdmin,
    required this.uploading,
    required this.onUpload,
  });

  final bool isAdmin;
  final bool uploading;
  final VoidCallback onUpload;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF262A32)),
      ),
      child: Column(
        children: [
          const Icon(Icons.photo_library_outlined, size: 32, color: _accent),
          const SizedBox(height: 15),
          Text(
            isAdmin
                ? 'Your portfolio is ready for its first project.'
                : 'Project previews are on the way.',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Text(
            isAdmin
                ? 'Upload an app screenshot or short demo video to showcase your work.'
                : 'New app screenshots and demo videos will be shared here.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: _muted),
          ),
          if (isAdmin) ...[
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: uploading ? null : onUpload,
              icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
              label: const Text('Upload first project'),
              style: FilledButton.styleFrom(
                backgroundColor: _accent,
                foregroundColor: _background,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SkillsSection extends StatelessWidget {
  const _SkillsSection({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final skills = [
      const _SkillGroup(
        icon: Icons.phone_android_rounded,
        title: 'Mobile development',
        skills: ['Flutter', 'Dart', 'Android / APK', 'iOS'],
      ),
      const _SkillGroup(
        icon: Icons.cloud_outlined,
        title: 'Backend & data',
        skills: ['Python', 'Firebase', 'Firestore', 'Firebase Auth'],
      ),
      const _SkillGroup(
        icon: Icons.code_rounded,
        title: 'Engineering',
        skills: [
          'API integration',
          'C programming',
          'App architecture',
          'Release builds',
        ],
      ),
    ];
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1088),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 22 : 36,
            vertical: 92,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _Eyebrow(label: 'WHAT I BRING'),
              const SizedBox(height: 17),
              const Text(
                'The right tools for\nthe whole product.',
                style: TextStyle(
                  fontSize: 36,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -1,
                ),
              ),
              const SizedBox(height: 34),
              LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth < 650
                      ? 1
                      : skills.length;
                  final width =
                      (constraints.maxWidth - (columns - 1) * 16) / columns;
                  return Wrap(
                    spacing: 16,
                    runSpacing: 16,
                    children: [
                      for (final skill in skills)
                        SizedBox(width: width, child: skill),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SkillGroup extends StatelessWidget {
  const _SkillGroup({
    required this.icon,
    required this.title,
    required this.skills,
  });

  final IconData icon;
  final String title;
  final List<String> skills;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(23),
      decoration: BoxDecoration(
        color: _surface,
        border: Border.all(color: const Color(0xFF262A32)),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: _accent),
          const SizedBox(height: 20),
          Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
          ),
          const SizedBox(height: 17),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final skill in skills) _TechnologyTag(label: skill),
            ],
          ),
        ],
      ),
    );
  }
}

class _TechnologyTag extends StatelessWidget {
  const _TechnologyTag({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFF20242C),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(label, style: const TextStyle(color: _muted, fontSize: 11)),
    );
  }
}

class _ContactSection extends StatelessWidget {
  const _ContactSection({required this.onHire});

  final VoidCallback onHire;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 980;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1088),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            compact ? 22 : 36,
            26,
            compact ? 22 : 36,
            88,
          ),
          child: Container(
            width: double.infinity,
            padding: EdgeInsets.all(compact ? 26 : 48),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: const LinearGradient(
                colors: [Color(0xFF202B1D), Color(0xFF151B17)],
              ),
              border: Border.all(color: const Color(0xFF35442A)),
            ),
            child: compact
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [_ContactCopy(onHire: onHire)],
                  )
                : Row(
                    children: [
                      const Expanded(child: _ContactHeading()),
                      const SizedBox(width: 24),
                      _HireButton(onHire: onHire),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _ContactCopy extends StatelessWidget {
  const _ContactCopy({required this.onHire});

  final VoidCallback onHire;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _ContactHeading(),
        const SizedBox(height: 25),
        _HireButton(onHire: onHire),
      ],
    );
  }
}

class _ContactHeading extends StatelessWidget {
  const _ContactHeading();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Eyebrow(label: 'HAVE A PROJECT IN MIND?'),
        SizedBox(height: 16),
        Text(
          'Let’s build something\npeople love to use.',
          style: TextStyle(
            fontSize: 34,
            height: 1.15,
            fontWeight: FontWeight.w700,
            letterSpacing: -1,
          ),
        ),
        SizedBox(height: 12),
        Text(
          'Tell me what you’re working on. I’ll help you turn it into a polished product.',
          style: TextStyle(color: _muted, height: 1.6),
        ),
      ],
    );
  }
}

class _HireButton extends StatelessWidget {
  const _HireButton({required this.onHire});

  final VoidCallback onHire;

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: onHire,
      icon: const Icon(Icons.north_east_rounded, size: 17),
      label: const Text('Start a conversation on Fiverr'),
      style: FilledButton.styleFrom(
        backgroundColor: _accent,
        foregroundColor: _background,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Color(0xFF20242B))),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: const Center(
        child: Text(
          '© 2026 Hanington  ·  Thoughtfully built with Flutter',
          style: TextStyle(color: _muted, fontSize: 12),
        ),
      ),
    );
  }
}

class _Eyebrow extends StatelessWidget {
  const _Eyebrow({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: const TextStyle(
        color: _accent,
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.7,
      ),
    );
  }
}

class _StatusMessage extends StatelessWidget {
  const _StatusMessage({required this.message, this.isError = false});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isError ? const Color(0xFF301D20) : const Color(0xFF1A2022),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isError ? const Color(0xFF64353A) : const Color(0xFF2C3931),
        ),
      ),
      child: Text(
        message,
        style: TextStyle(color: isError ? const Color(0xFFFFB4AB) : _muted),
      ),
    );
  }
}

class _LoginCredentials {
  const _LoginCredentials(this.email, this.password);

  final String email;
  final String password;
}

class AdminLoginDialog extends StatefulWidget {
  const AdminLoginDialog({super.key});

  @override
  State<AdminLoginDialog> createState() => _AdminLoginDialogState();
}

class _AdminLoginDialogState extends State<AdminLoginDialog> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: _surface,
      title: const Text('Administrator sign in'),
      content: SizedBox(
        width: 390,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(
                  labelText: 'Email',
                  border: OutlineInputBorder(),
                ),
                validator: (value) => value == null || !value.contains('@')
                    ? 'Enter a valid email.'
                    : null,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _password,
                obscureText: _obscure,
                autofillHints: const [AutofillHints.password],
                decoration: InputDecoration(
                  labelText: 'Password',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    tooltip: _obscure ? 'Show password' : 'Hide password',
                    onPressed: () => setState(() => _obscure = !_obscure),
                    icon: Icon(
                      _obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
                validator: (value) => value == null || value.isEmpty
                    ? 'Enter your password.'
                    : null,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (_formKey.currentState!.validate()) {
              Navigator.pop(
                context,
                _LoginCredentials(_email.text.trim(), _password.text),
              );
            }
          },
          child: const Text('Sign in'),
        ),
      ],
    );
  }
}

class UploadDraft {
  const UploadDraft({
    required this.title,
    required this.description,
    required this.stack,
    required this.bytes,
    required this.fileName,
    required this.contentType,
    required this.mediaType,
  });

  final String title;
  final String description;
  final List<String> stack;
  final Uint8List bytes;
  final String fileName;
  final String contentType;
  final String mediaType;
}

class UploadProjectDialog extends StatefulWidget {
  const UploadProjectDialog({super.key});

  @override
  State<UploadProjectDialog> createState() => _UploadProjectDialogState();
}

class _UploadProjectDialogState extends State<UploadProjectDialog> {
  static const _allowedTypes = {
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'webp': 'image/webp',
    'gif': 'image/gif',
    'mp4': 'video/mp4',
    'webm': 'video/webm',
    'mov': 'video/quicktime',
  };
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _stack = TextEditingController(text: 'Flutter, Firebase');
  PlatformFile? _file;
  Uint8List? _fileBytes;
  bool _picking = false;
  String? _fileError;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _stack.dispose();
    super.dispose();
  }

  Future<void> _chooseFile() async {
    setState(() {
      _picking = true;
      _fileError = null;
    });
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: _allowedTypes.keys.toList(),
      );
      if (!mounted) return;
      if (file == null) return;
      final fileSize = await file.length();
      if (!mounted) return;
      if (fileSize == null) {
        setState(
          () => _fileError = 'Could not determine the selected file size. Please try another file.',
        );
        return;
      }
      if (fileSize > 50 * 1024 * 1024) {
        setState(() => _fileError = 'Choose a file smaller than 50 MB.');
        return;
      }
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      if (bytes.length > 50 * 1024 * 1024) {
        setState(() => _fileError = 'Choose a file smaller than 50 MB.');
        return;
      }
      if (!mounted) return;
      setState(() {
        _file = file;
        _fileBytes = bytes;
      });
    } catch (error) {
      if (!mounted) return;
      setState(
        () => _fileError = 'Could not open or read the selected file: $error',
      );
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final file = _file;
    final bytes = _fileBytes;
    if (file == null || bytes == null) {
      setState(() => _fileError = 'Select an image or video first.');
      return;
    }
    final extension = file.extension?.toLowerCase();
    final contentType = extension == null ? null : _allowedTypes[extension];
    if (contentType == null) {
      setState(() => _fileError = 'That file type is not supported.');
      return;
    }
    final draft = UploadDraft(
      title: _title.text.trim(),
      description: _description.text.trim(),
      stack: _stack.text
          .split(',')
          .map((item) => item.trim())
          .where((item) => item.isNotEmpty)
          .toList(),
      bytes: bytes,
      fileName: file.name,
      contentType: contentType,
      mediaType: contentType.startsWith('video/') ? 'video' : 'image',
    );
    Navigator.pop(context, draft);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: _surface,
      title: const Text('Add a portfolio project'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _title,
                  maxLength: 80,
                  decoration: const InputDecoration(
                    labelText: 'Project title',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Add a project title.'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _description,
                  maxLength: 280,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Short description',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _stack,
                  decoration: const InputDecoration(
                    labelText: 'Tech stack',
                    hintText: 'Flutter, Python, Firebase',
                    helperText: 'Separate each technology with a comma.',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 14),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: _picking ? null : _chooseFile,
                    icon: _picking
                        ? const SizedBox(
                            height: 16,
                            width: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.attach_file),
                    label: Text(_file?.name ?? 'Browse an image or video'),
                  ),
                ),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Choose an image or video from this device. '
                    'JPG, PNG, WebP, GIF, MP4, WebM or MOV · max 50 MB',
                    style: TextStyle(color: _muted, fontSize: 12),
                  ),
                ),
                if (_fileError != null) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _fileError!,
                      style: const TextStyle(color: Color(0xFFFFB4AB)),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _picking ? null : _submit,
          style: FilledButton.styleFrom(
            backgroundColor: _accent,
            foregroundColor: _background,
          ),
          child: const Text('Upload project'),
        ),
      ],
    );
  }
}
