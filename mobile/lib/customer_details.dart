part of 'main.dart';

class _CustomerDetailsPage extends StatefulWidget {
  const _CustomerDetailsPage({required this.api});
  final RestaurantApi api;

  @override
  State<_CustomerDetailsPage> createState() => _CustomerDetailsPageState();
}

class _CustomerDetailsPageState extends State<_CustomerDetailsPage> {
  static Future<void>? _googleInitialization;
  final _form = GlobalKey<FormState>();
  final _fields = {
    for (final key in ['Name', 'Email', 'Phone', 'Address'])
      key: TextEditingController(),
  };
  FirebaseAuth? _auth;
  User? _user;
  bool _loadingDetails = true;
  bool _authBusy = true;
  bool _saving = false;
  String? _authError;
  String? _detailsMessage;

  @override
  void initState() {
    super.initState();
    _loadDetails();
    _connectAuth();
  }

  Future<void> _loadDetails() async {
    try {
      final saved = await _local(widget.api, 'taste');
      if (!mounted) return;
      for (final field in _fields.entries) {
        field.value.text = saved[field.key]?.toString() ?? '';
      }
      _prefillGoogleDetails();
    } catch (_) {
      if (mounted) _detailsMessage = 'Could not load your saved details.';
    } finally {
      if (mounted) setState(() => _loadingDetails = false);
    }
  }

  Future<void> _connectAuth() async {
    if (!mounted) return;
    setState(() {
      _authBusy = true;
      _authError = null;
    });
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp().timeout(const Duration(seconds: 8));
      }
      final auth = FirebaseAuth.instance;
      if (!mounted) return;
      _auth = auth;
      _user = auth.currentUser;
      if (!_loadingDetails) _prefillGoogleDetails();
    } catch (_) {
      if (mounted) _authError = 'Google sign-in is unavailable. Please retry.';
    } finally {
      if (mounted) setState(() => _authBusy = false);
    }
  }

  void _prefillGoogleDetails() {
    final user = _user;
    if (user == null) return;
    final name = _fields['Name']!;
    final email = _fields['Email']!;
    if (name.text.trim().isEmpty) name.text = user.displayName ?? '';
    if (email.text.trim().isEmpty) email.text = user.email ?? '';
  }

  Future<void> _toggleGoogleSession() async {
    final auth = _auth;
    if (auth == null) {
      await _connectAuth();
      if (!mounted || _auth == null) return;
    }
    if (!mounted || _authBusy) return;
    final signingOut = _user != null;
    setState(() {
      _authBusy = true;
      _authError = null;
    });
    try {
      final google = GoogleSignIn.instance;
      if (signingOut) {
        await _auth!.signOut();
        if (_googleInitialization != null) await google.signOut();
      } else {
        _googleInitialization ??= google.initialize();
        try {
          await _googleInitialization;
        } catch (_) {
          _googleInitialization = null;
          rethrow;
        }
        final account = await google.authenticate();
        final token = account.authentication.idToken;
        if (token == null)
          throw StateError('Google sign-in returned no ID token.');
        await _auth!.signInWithCredential(
          GoogleAuthProvider.credential(idToken: token),
        );
      }
    } on GoogleSignInException catch (error) {
      if (mounted && error.code != GoogleSignInExceptionCode.canceled) {
        _authError = signingOut
            ? 'Could not complete sign-out. Try again.'
            : 'Could not sign in with Google. Try again.';
      }
    } catch (_) {
      if (mounted)
        _authError = signingOut
            ? 'Could not complete sign-out. Try again.'
            : 'Could not sign in with Google. Try again.';
    } finally {
      if (mounted) {
        setState(() {
          _user = _auth?.currentUser;
          _authBusy = false;
        });
        if (!_loadingDetails) _prefillGoogleDetails();
      }
    }
  }

  Future<void> _saveDetails() async {
    if (_saving || !_form.currentState!.validate()) return;
    final values = {
      for (final field in _fields.entries) field.key: field.value.text.trim(),
    };
    setState(() {
      _saving = true;
      _detailsMessage = null;
    });
    try {
      final profile = await _local(widget.api, 'taste');
      await widget.api.storage.write(
        key: 'taste',
        value: jsonEncode({...profile, ...values}),
      );
      if (mounted) _detailsMessage = 'Details saved on this phone.';
    } catch (_) {
      if (mounted)
        _detailsMessage = 'Could not save your details. Please try again.';
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    for (final controller in _fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Widget _input(
    String key,
    String label,
    IconData icon, {
    TextInputType? keyboard,
    String? autofill,
    int maxLength = 100,
    int lines = 1,
    String? Function(String?)? validate,
  }) => TextFormField(
    controller: _fields[key],
    enabled: !_saving && !_loadingDetails,
    keyboardType: keyboard,
    autofillHints: autofill == null ? null : [autofill],
    maxLength: maxLength,
    maxLines: lines,
    decoration: InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon),
      counterText: '',
    ),
    validator: validate,
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Your details')),
    body: SafeArea(
      child: Form(
        key: _form,
        child: AutofillGroup(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              const HousePageHeading(
                'Make checkout quicker',
                subtitle: 'This only takes a minute.',
              ),
              const SizedBox(height: 16),
              if (_user case final user?)
                Text(
                  'Signed in as ${user.email ?? user.displayName ?? 'Google user'}',
                ),
              OutlinedButton.icon(
                onPressed: _authBusy ? null : _toggleGoogleSession,
                icon: const Icon(Icons.account_circle_outlined),
                label: Text(
                  _user == null ? 'Continue with Google' : 'Sign out of Google',
                ),
              ),
              if (_authBusy)
                const LinearProgressIndicator(
                  semanticsLabel: 'Checking Google sign-in',
                ),
              if (_authError case final message?)
                Text(message, style: const TextStyle(color: houseError)),
              const SizedBox(height: 24),
              Text('Enter your details manually', style: houseTitle(26)),
              const Text(
                'Save your contact details on this phone for next time.',
              ),
              const SizedBox(height: 12),
              _input(
                'Name',
                'Full name',
                Icons.person_outline,
                autofill: AutofillHints.name,
                maxLength: 80,
              ),
              const SizedBox(height: 10),
              _input(
                'Email',
                'Email',
                Icons.mail_outline,
                keyboard: TextInputType.emailAddress,
                autofill: AutofillHints.email,
                maxLength: 254,
                validate: (value) {
                  final email = value?.trim() ?? '';
                  return email.isEmpty ||
                          RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)
                      ? null
                      : 'Enter a valid email address.';
                },
              ),
              const SizedBox(height: 10),
              _input(
                'Phone',
                'Phone number',
                Icons.phone_outlined,
                keyboard: TextInputType.phone,
                autofill: AutofillHints.telephoneNumber,
                maxLength: 25,
                validate: (value) {
                  final phone = value?.trim() ?? '';
                  final digits = phone.replaceAll(RegExp(r'\D'), '').length;
                  return phone.isEmpty ||
                          (RegExp(r'^\+?[0-9\s()-]+$').hasMatch(phone) &&
                              digits >= 7 &&
                              digits <= 15)
                      ? null
                      : 'Enter a valid phone number.';
                },
              ),
              const SizedBox(height: 10),
              _input(
                'Address',
                'Address',
                Icons.location_on_outlined,
                keyboard: TextInputType.streetAddress,
                autofill: AutofillHints.fullStreetAddress,
                maxLength: 220,
                lines: 2,
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: _saving || _loadingDetails ? null : _saveDetails,
                child: Text(_saving ? 'Saving…' : 'Save details'),
              ),
              if (_detailsMessage case final message?)
                Semantics(liveRegion: true, child: Text(message)),
            ],
          ),
        ),
      ),
    ),
  );
}
