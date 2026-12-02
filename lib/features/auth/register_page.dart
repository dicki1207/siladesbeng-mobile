import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:siladesbeng_mobile/core/api_config.dart';
import 'package:siladesbeng_mobile/features/auth/register_otp_page.dart';

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _nameController = TextEditingController();
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _passwordConfirmController = TextEditingController();

  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _obscurePasswordConfirm = true;

  List<dynamic> _kecamatanList = [];
  String? _selectedKecamatanId;
  List<dynamic> _desaList = [];
  String? _selectedDesaId;
  bool _isLoadingRegions = false;

  @override
  void initState() {
    super.initState();
    _fetchRegions();
  }

  Future<void> _fetchRegions() async {
    setState(() => _isLoadingRegions = true);
    try {
      final res = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/api/kemitraan/regions'),
      );
      final data = json.decode(res.body);
      if (data['status'] == 'success') {
        final List<dynamic> allKecamatan = (data['data'] as List?) ?? [];
        // Fokuskan ke Kecamatan Bengkalis sesuai aturan validasi backend
        final bengkalisOnly = allKecamatan.where((k) {
          final name = (k['name'] ?? '').toString().toLowerCase();
          return name.contains('bengkalis');
        }).toList();
        final resolvedKecamatan =
            bengkalisOnly.isNotEmpty ? bengkalisOnly : allKecamatan;

        if (mounted) {
          setState(() {
            _kecamatanList = resolvedKecamatan;
            if (_kecamatanList.isNotEmpty) {
              _selectedKecamatanId = _kecamatanList.first['id'].toString();
              _desaList = (_kecamatanList.first['children'] as List?) ?? [];
              _selectedDesaId = _desaList.isNotEmpty
                  ? _desaList.first['id'].toString()
                  : null;
            }
          });
        }
      }
    } catch (e) {
      debugPrint('Gagal mengambil data wilayah: $e');
    } finally {
      if (mounted) setState(() => _isLoadingRegions = false);
    }
  }

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    final username = _usernameController.text.trim();
    final email = _emailController.text.trim();
    final phone = _phoneController.text.trim();
    final password = _passwordController.text;
    final passwordConfirm = _passwordConfirmController.text;

    if (name.isEmpty || username.isEmpty || email.isEmpty || phone.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Mohon lengkapi nama, username, email, dan nomor telepon.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }
    if (_selectedDesaId == null || _selectedDesaId!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Mohon pilih Desa / Kelurahan terlebih dahulu.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }
    if (password.length < 8) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Kata sandi minimal 8 karakter.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }
    if (password != passwordConfirm) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Konfirmasi kata sandi tidak cocok.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final url = Uri.parse('${ApiConfig.baseUrl}/api/register');
      final body = {
        'email': email,
        'password': password,
        'nik': '-',
        'username': username,
        'name': name,
        'phone': phone,
        'address': '-',
        'gender': 'laki-laki',
        'region_id': _selectedDesaId!,
        'password_confirmation': passwordConfirm,
      };

      final response = await http.post(
        url,
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/x-www-form-urlencoded',
        },
        body: body,
      );
      final data = json.decode(response.body);

      if (!mounted) return;

      if (response.statusCode == 200 || response.statusCode == 201) {
        // Navigasi ke halaman verifikasi OTP penuh (bukan pop up)
        final isVerified = await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => RegisterOtpPage(
              email: _emailController.text.trim(),
              phone: _phoneController.text.trim(),
            ),
          ),
        );

        if (isVerified == true && mounted) {
          Navigator.pop(context, true); // Selesai register & kembali
        }
      } else {
        String errorMsg = data['message'] ?? 'Gagal';
        if (data['errors'] != null) {
          errorMsg = (data['errors'] as Map<String, dynamic>).values.first[0]
              .toString();
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $errorMsg'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal: $e'), backgroundColor: Colors.redAccent),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String labelText,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
    bool obscureText = false,
    Widget? suffixIcon,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(5),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: TextField(
        controller: controller,
        obscureText: obscureText,
        keyboardType: keyboardType,
        decoration: InputDecoration(
          labelText: labelText,
          border: InputBorder.none,
          prefixIcon: Icon(icon, color: Colors.blueGrey),
          suffixIcon: suffixIcon,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 15,
          ),
        ),
      ),
    );
  }

  Widget _buildDropdown({
    required String labelText,
    required IconData icon,
    required String? value,
    required List<DropdownMenuItem<String>> items,
    required void Function(String?) onChanged,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(5),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: DropdownButtonFormField<String>(
        initialValue: value,
        items: items,
        onChanged: onChanged,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: labelText,
          border: InputBorder.none,
          prefixIcon: Icon(icon, color: Colors.blueGrey),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 15,
          ),
        ),
        icon: const Padding(
          padding: EdgeInsets.only(right: 16.0),
          child: Icon(Icons.arrow_drop_down),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Daftar Akun Baru'),
        centerTitle: true,
        elevation: 0,
        backgroundColor: Theme.of(context).primaryColor,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Lengkapi data diri Anda di bawah ini untuk membuat akun warga SegiDaerah.',
              style: TextStyle(
                fontSize: 13.5,
                height: 1.45,
                color: Colors.grey[600],
              ),
            ),
            const SizedBox(height: 18),

            _buildTextField(
              controller: _nameController,
              labelText: 'Nama Lengkap',
              icon: Icons.person_outline,
            ),
            _buildTextField(
              controller: _usernameController,
              labelText: 'Nama Pengguna (Username)',
              icon: Icons.alternate_email,
            ),
            _buildTextField(
              controller: _emailController,
              labelText: 'Email',
              icon: Icons.email_outlined,
              keyboardType: TextInputType.emailAddress,
            ),
            _buildTextField(
              controller: _phoneController,
              labelText: 'Nomor Telepon',
              icon: Icons.phone_android_outlined,
              keyboardType: TextInputType.phone,
            ),

            if (_isLoadingRegions)
              const Padding(
                padding: EdgeInsets.all(16.0),
                child: Center(child: CircularProgressIndicator()),
              )
            else ...[
              _buildDropdown(
                labelText: 'Kecamatan',
                icon: Icons.map_outlined,
                value: _selectedKecamatanId,
                items: _kecamatanList.map((kec) {
                  return DropdownMenuItem<String>(
                    value: kec['id'].toString(),
                    child: Text(kec['name'] ?? ''),
                  );
                }).toList(),
                onChanged: (val) {
                  setState(() {
                    _selectedKecamatanId = val;
                    _selectedDesaId = null;
                    _desaList = [];
                    if (val != null) {
                      final selectedKec = _kecamatanList.firstWhere(
                        (k) => k['id'].toString() == val,
                        orElse: () => null,
                      );
                      if (selectedKec != null &&
                          selectedKec['children'] != null) {
                        _desaList = selectedKec['children'];
                      }
                    }
                  });
                },
              ),
              if (_selectedKecamatanId != null)
                _buildDropdown(
                  labelText: 'Desa / Kelurahan',
                  icon: Icons.location_city_outlined,
                  value: _selectedDesaId,
                  items: _desaList.map((desa) {
                    return DropdownMenuItem<String>(
                      value: desa['id'].toString(),
                      child: Text(desa['name'] ?? ''),
                    );
                  }).toList(),
                  onChanged: (val) {
                    setState(() {
                      _selectedDesaId = val;
                    });
                  },
                ),
            ],

            _buildTextField(
              controller: _passwordController,
              labelText: 'Kata Sandi',
              icon: Icons.lock_outline,
              obscureText: _obscurePassword,
              suffixIcon: IconButton(
                icon: Icon(
                  _obscurePassword ? Icons.visibility_off : Icons.visibility,
                  color: Colors.blueGrey,
                ),
                onPressed: () {
                  setState(() {
                    _obscurePassword = !_obscurePassword;
                  });
                },
              ),
            ),
            _buildTextField(
              controller: _passwordConfirmController,
              labelText: 'Konfirmasi Kata Sandi',
              icon: Icons.lock_reset_outlined,
              obscureText: _obscurePasswordConfirm,
              suffixIcon: IconButton(
                icon: Icon(
                  _obscurePasswordConfirm
                      ? Icons.visibility_off
                      : Icons.visibility,
                  color: Colors.blueGrey,
                ),
                onPressed: () {
                  setState(() {
                    _obscurePasswordConfirm = !_obscurePasswordConfirm;
                  });
                },
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: _isLoading ? null : _submit,
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
                backgroundColor: Theme.of(context).primaryColor,
                foregroundColor: Colors.white,
              ),
              child: _isLoading
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Text(
                      'Daftar Sekarang',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }
}
