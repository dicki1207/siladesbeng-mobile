import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:siladesbeng_mobile/services/news_service.dart';
import 'package:siladesbeng_mobile/widgets/animated_success_dialog.dart';
import 'package:siladesbeng_mobile/widgets/custom_cached_image.dart';

class CreateNewsPage extends StatefulWidget {
  final String? initialCategory;
  final int? existingAnnouncementId;
  final int? contributionToId;
  final String? contributionTitle;
  final bool openWorkspaceInitially;

  const CreateNewsPage({
    super.key,
    this.initialCategory,
    this.existingAnnouncementId,
    this.contributionToId,
    this.contributionTitle,
    this.openWorkspaceInitially = false,
  });

  @override
  State<CreateNewsPage> createState() => _CreateNewsPageState();
}

class _CreateNewsPageState extends State<CreateNewsPage>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final NewsService _newsService = NewsService();
  final ImagePicker _picker = ImagePicker();

  late TabController _tabController;

  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _descController = TextEditingController();
  final TextEditingController _locationController = TextEditingController();
  final TextEditingController _dateController = TextEditingController();
  final TextEditingController _factsController = TextEditingController();
  final TextEditingController _workspaceSearchController =
      TextEditingController();

  String _postCategory = 'Berita'; // 'Berita' or 'Pengumuman'
  String _selectedType = 'Event'; // 'Event', 'Gotong Royong', 'Pengumuman'
  final List<File> _selectedImages = [];
  List<Map<String, dynamic>> _existingServerImages = [];

  bool _isSubmitting = false;
  bool _isLoadingAi = false;
  bool _showAiComposeBox = false;
  bool _isManager = false;
  DateTime? _rawDate;

  // Existing item state (when editing / reviewing a submission)
  int? _activeAnnouncementId;
  String _activeWorkflowState = 'draft';
  String? _rejectionReason;
  bool _canPublishActive = false;
  List<Map<String, dynamic>> _targetRegions = [];
  int? _selectedTargetRegionId;

  // Workspace list state ("Kiriman Saya" / "Ruang Kelola Kabar")
  List<Map<String, dynamic>> _workspaceItems = [];
  bool _isLoadingWorkspace = false;
  String _selectedStateFilter = '';

  final List<Map<String, dynamic>> _activityTypes = const [
    {
      'value': 'Event',
      'label': 'Kegiatan / Acara',
      'icon': Icons.festival_rounded,
      'color': Color(0xFF2563EB),
    },
    {
      'value': 'Gotong Royong',
      'label': 'Gotong Royong',
      'icon': Icons.volunteer_activism_rounded,
      'color': Color(0xFF10B981),
    },
    {
      'value': 'Pengumuman',
      'label': 'Pengumuman',
      'icon': Icons.campaign_rounded,
      'color': Color(0xFFF59E0B),
    },
  ];

  static const Map<String, String> _workflowStateLabels = {
    'draft': 'Draf — Belum Dikirim',
    'pending': 'Menunggu Peninjauan Admin',
    'review': 'Sedang Diperiksa Admin',
    'published': 'Sudah Terbit',
    'scheduled': 'Dijadwalkan Terbit',
    'merged': 'Digabungkan ke Berita Utama',
    'rejected': 'Tidak Diterbitkan',
    'cancelled': 'Kegiatan Dibatalkan',
    'archived': 'Diarsipkan',
  };

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.openWorkspaceInitially ? 1 : 0,
    );
    _rawDate = DateTime.now();
    _dateController.text = DateFormat('yyyy-MM-dd').format(_rawDate!);

    if (widget.initialCategory == 'Pengumuman') {
      _postCategory = 'Pengumuman';
      _selectedType = 'Pengumuman';
    } else {
      _postCategory = 'Berita';
      _selectedType = 'Event';
    }

    if (widget.contributionToId != null && widget.contributionTitle != null) {
      _titleController.text = 'Dokumentasi: ${widget.contributionTitle}';
    }

    _activeAnnouncementId = widget.existingAnnouncementId;
    _initUserRoleAndData();
  }

  Future<void> _initUserRoleAndData() async {
    final prefs = await SharedPreferences.getInstance();
    final role = (prefs.getString('user_role') ?? '').toLowerCase();
    final isMgr = role == 'rt' ||
        role == 'rw' ||
        role == 'admin' ||
        role == 'admin_rt' ||
        role == 'admin_rw' ||
        role == 'admin_desa' ||
        role == 'super_admin';

    if (mounted) {
      setState(() {
        _isManager = isMgr;
        _canPublishActive = isMgr;
      });
    }

    if (_activeAnnouncementId != null) {
      await _loadExistingItemIntoEditor(_activeAnnouncementId!);
    }
    await _fetchWorkspaceItems();
  }

  Future<void> _fetchWorkspaceItems() async {
    if (!mounted) return;
    setState(() => _isLoadingWorkspace = true);
    final res = await _newsService.getWorkspaceItems(
      search: _workspaceSearchController.text,
      state: _selectedStateFilter.isEmpty ? null : _selectedStateFilter,
    );
    if (!mounted) return;
    setState(() {
      _isLoadingWorkspace = false;
      if (res['success'] == true && res['items'] is List) {
        _workspaceItems = (res['items'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      } else {
        _workspaceItems = [];
      }
    });
  }

  Future<void> _loadExistingItemIntoEditor(int id) async {
    setState(() => _isSubmitting = true);
    final claimRes = await _newsService.claimWorkspaceItem(id);
    String? token;
    if (claimRes['success'] == true) {
      token = claimRes['token']?.toString();
    }
    final state = await _newsService.getWorkspaceItemState(
      id,
      editorialToken: token,
    );
    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (state == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Detail kiriman tidak ditemukan atau akses ditolak.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    final dataMap = state['data'] is Map
        ? Map<String, dynamic>.from(state['data'] as Map)
        : <String, dynamic>{};

    final List<Map<String, dynamic>> targets = (state['targets'] is List)
        ? (state['targets'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList()
        : [];

    final List<Map<String, dynamic>> serverImgs = (state['images'] is List)
        ? (state['images'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList()
        : [];

    setState(() {
      _activeAnnouncementId = id;
      _activeWorkflowState = state['state']?.toString() ?? 'draft';
      _rejectionReason = state['rejection_reason']?.toString();
      _canPublishActive = state['can_publish'] == true;
      _postCategory = state['category']?.toString() ?? 'Berita';
      _targetRegions = targets;

      final rawTargetId =
          int.tryParse(dataMap['target_audience_id']?.toString() ?? '');
      if (rawTargetId != null) {
        _selectedTargetRegionId = rawTargetId;
      } else if (targets.isNotEmpty) {
        _selectedTargetRegionId =
            int.tryParse(targets.first['id']?.toString() ?? '');
      }

      _titleController.text =
          (dataMap['title'] ?? state['title'] ?? '').toString();
      _descController.text = (dataMap['description'] ?? '').toString();
      _locationController.text = (dataMap['location'] ?? '').toString();

      final rawEventDate = (dataMap['event_date'] ?? '').toString();
      if (rawEventDate.isNotEmpty) {
        final parsed = DateTime.tryParse(rawEventDate);
        if (parsed != null) {
          _rawDate = parsed;
          _dateController.text = DateFormat('yyyy-MM-dd').format(parsed);
        } else {
          _dateController.text = rawEventDate.split('T').first;
        }
      }

      final rawType = (dataMap['type'] ?? 'Event').toString();
      if (rawType == 'Gotong Royong' ||
          rawType == 'Pengumuman' ||
          rawType == 'Event') {
        _selectedType = rawType;
      }

      _existingServerImages = serverImgs;
      _selectedImages.clear();
    });

    _tabController.animateTo(0);
  }

  void _resetToNewDraft() {
    setState(() {
      _activeAnnouncementId = null;
      _activeWorkflowState = 'draft';
      _rejectionReason = null;
      _canPublishActive = _isManager;
      _titleController.clear();
      _descController.clear();
      _locationController.clear();
      _factsController.clear();
      _selectedImages.clear();
      _existingServerImages.clear();
      _rawDate = DateTime.now();
      _dateController.text = DateFormat('yyyy-MM-dd').format(_rawDate!);
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _titleController.dispose();
    _descController.dispose();
    _locationController.dispose();
    _dateController.dispose();
    _factsController.dispose();
    _workspaceSearchController.dispose();
    super.dispose();
  }

  Future<void> _pickImages(ImageSource source) async {
    try {
      if (source == ImageSource.gallery) {
        final pickedList = await _picker.pickMultiImage(
          imageQuality: 82,
          maxWidth: 1600,
        );
        if (pickedList.isNotEmpty) {
          setState(() {
            for (final item in pickedList) {
              if (_selectedImages.length < 8) {
                _selectedImages.add(File(item.path));
              }
            }
          });
        }
      } else {
        final picked = await _picker.pickImage(
          source: source,
          imageQuality: 82,
          maxWidth: 1600,
        );
        if (picked != null && _selectedImages.length < 8) {
          setState(() {
            _selectedImages.add(File(picked.path));
          });
        }
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal mengambil gambar: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  void _showImageSourcePicker() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 24.h),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Tambah Foto Dokumentasi (Maks. 8 Foto)',
              style: TextStyle(
                fontSize: 16.sp,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
            ),
            SizedBox(height: 16.h),
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () {
                      Navigator.pop(ctx);
                      _pickImages(ImageSource.camera);
                    },
                    borderRadius: BorderRadius.circular(16.r),
                    child: Container(
                      padding: EdgeInsets.symmetric(vertical: 18.h),
                      decoration: BoxDecoration(
                        color: const Color(0xFF2563EB).withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(16.r),
                        border: Border.all(
                          color: const Color(0xFF2563EB).withValues(alpha: 0.2),
                        ),
                      ),
                      child: Column(
                        children: [
                          Icon(
                            Icons.camera_alt_rounded,
                            size: 32.sp,
                            color: const Color(0xFF2563EB),
                          ),
                          SizedBox(height: 8.h),
                          Text(
                            'Kamera',
                            style: TextStyle(
                              fontSize: 13.sp,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF2563EB),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                SizedBox(width: 14.w),
                Expanded(
                  child: InkWell(
                    onTap: () {
                      Navigator.pop(ctx);
                      _pickImages(ImageSource.gallery);
                    },
                    borderRadius: BorderRadius.circular(16.r),
                    child: Container(
                      padding: EdgeInsets.symmetric(vertical: 18.h),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(16.r),
                        border: Border.all(
                          color: const Color(0xFF10B981).withValues(alpha: 0.2),
                        ),
                      ),
                      child: Column(
                        children: [
                          Icon(
                            Icons.photo_library_rounded,
                            size: 32.sp,
                            color: const Color(0xFF10B981),
                          ),
                          SizedBox(height: 8.h),
                          Text(
                            'Galeri (Multi-Foto)',
                            style: TextStyle(
                              fontSize: 13.sp,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF10B981),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _rawDate ?? now,
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now.add(const Duration(days: 365)),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: Color(0xFF2563EB),
              onPrimary: Colors.white,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() {
        _rawDate = picked;
        _dateController.text = DateFormat('yyyy-MM-dd').format(picked);
      });
    }
  }

  Future<void> _runAiAssistant(String mode) async {
    if (mode == 'compose' && _factsController.text.trim().length < 10) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Tuliskan minimal beberapa poin fakta kegiatan terlebih dahulu.',
          ),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }
    if (mode == 'correct' && _descController.text.trim().length < 10) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Isi naskah cerita terlebih dahulu sebelum memeriksa ejaan.',
          ),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() => _isLoadingAi = true);
    final res = await _newsService.assistWithAi(
      mode: mode,
      category: _postCategory,
      title: _titleController.text.trim(),
      description: _descController.text.trim(),
      facts: _factsController.text.trim(),
      location: _locationController.text.trim(),
      eventDate: _dateController.text.trim(),
    );
    if (!mounted) return;
    setState(() => _isLoadingAi = false);

    if (res['success'] != true) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res['message']?.toString() ?? 'Bantuan AI belum tersedia saat ini.',
          ),
          backgroundColor: Colors.orange[800],
        ),
      );
      return;
    }

    final suggestedTitle = res['title']?.toString() ?? '';
    final suggestedBody = res['description']?.toString() ?? '';
    final List<String> questions = (res['questions'] is List)
        ? List<String>.from(res['questions'] as List)
        : [];

    if (!mounted) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.82,
        ),
        padding: EdgeInsets.all(20.w),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.auto_awesome_rounded,
                    color: Color(0xFF2563EB),
                  ),
                  SizedBox(width: 8.w),
                  Expanded(
                    child: Text(
                      'Usulan Naskah Asisten AI',
                      style: TextStyle(
                        fontSize: 16.sp,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: 6.h),
              Text(
                'Periksa kembali nama, tanggal, dan fakta kegiatan sebelum menerapkan hasil AI.',
                style: TextStyle(
                  fontSize: 12.sp,
                  color: isDark ? Colors.white70 : Colors.grey[600],
                ),
              ),
              SizedBox(height: 14.h),
              if (suggestedTitle.isNotEmpty) ...[
                Text(
                  'Usulan Judul:',
                  style: TextStyle(
                    fontSize: 12.sp,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF2563EB),
                  ),
                ),
                SizedBox(height: 4.h),
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.all(12.w),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF0F172A)
                        : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                  child: Text(
                    suggestedTitle,
                    style: TextStyle(
                      fontSize: 13.5.sp,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                SizedBox(height: 12.h),
              ],
              if (suggestedBody.isNotEmpty) ...[
                Text(
                  'Usulan Isi Naskah:',
                  style: TextStyle(
                    fontSize: 12.sp,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF2563EB),
                  ),
                ),
                SizedBox(height: 4.h),
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.all(12.w),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF0F172A)
                        : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                  child: Text(
                    suggestedBody,
                    style: TextStyle(fontSize: 13.sp, height: 1.45),
                  ),
                ),
                SizedBox(height: 12.h),
              ],
              if (questions.isNotEmpty) ...[
                Text(
                  'Detail Tambahan yang Disarankan:',
                  style: TextStyle(
                    fontSize: 12.sp,
                    fontWeight: FontWeight.bold,
                    color: Colors.amber[800],
                  ),
                ),
                SizedBox(height: 6.h),
                ...questions.map(
                  (q) => Padding(
                    padding: EdgeInsets.only(bottom: 4.h),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('• '),
                        Expanded(
                          child: Text(
                            q,
                            style: TextStyle(fontSize: 12.sp),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(height: 12.h),
              ],
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: OutlinedButton.styleFrom(
                        padding: EdgeInsets.symmetric(vertical: 12.h),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12.r),
                        ),
                      ),
                      child: const Text('Tetap Tulisan Saya'),
                    ),
                  ),
                  SizedBox(width: 10.w),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () {
                        setState(() {
                          if (suggestedTitle.isNotEmpty) {
                            _titleController.text = suggestedTitle;
                          }
                          if (suggestedBody.isNotEmpty) {
                            _descController.text = suggestedBody;
                          }
                        });
                        Navigator.pop(ctx);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF2563EB),
                        foregroundColor: Colors.white,
                        padding: EdgeInsets.symmetric(vertical: 12.h),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12.r),
                        ),
                      ),
                      child: const Text('Pakai Usulan AI'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _submitNews({bool saveAsDraft = false}) async {
    if (!saveAsDraft && !_formKey.currentState!.validate()) return;

    if (widget.contributionToId != null &&
        _selectedImages.isEmpty &&
        _existingServerImages.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Tambahkan minimal 1 foto dokumentasi untuk melengkapi berita ini.',
          ),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    final result = await _newsService.createNews(
      title: _titleController.text.trim(),
      type: _selectedType,
      category: _postCategory,
      description: _descController.text.trim(),
      location: _locationController.text.trim(),
      eventDate: _dateController.text.trim(),
      imagePaths: _selectedImages.map((f) => f.path).toList(),
      existingId: _activeAnnouncementId,
      contributionTo: widget.contributionToId,
      targetAudienceId: _selectedTargetRegionId,
      saveAsDraft: saveAsDraft,
    );

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (result['success'] == true) {
      final state = result['workflow_state']?.toString() ?? 'published';
      if (saveAsDraft) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result['message']?.toString() ?? 'Draf berhasil disimpan.',
            ),
            backgroundColor: const Color(0xFF10B981),
          ),
        );
        await _fetchWorkspaceItems();
        return;
      }

      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AnimatedSuccessDialog(
          message: state == 'published'
              ? 'Berhasil Diterbitkan!'
              : 'Kiriman Terkirim ke Admin!',
          subMessage: result['message']?.toString() ??
              'Kabar dari lingkungan Anda telah diproses.',
          isLogout: false,
        ),
      ).then((_) {
        if (mounted) Navigator.pop(context, true);
      });
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.error_outline_rounded, color: Colors.white),
              const SizedBox(width: 8),
              Expanded(
                child: Text(result['message'] ?? 'Gagal memproses kiriman'),
              ),
            ],
          ),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12.r),
          ),
        ),
      );
    }
  }

  Future<void> _showRejectOrCancelDialog(String actionType) async {
    if (_activeAnnouncementId == null) return;
    final TextEditingController reasonCtrl = TextEditingController();
    String selectedPreset = 'Informasi tidak dapat dikonfirmasi';
    final List<String> presets = [
      'Informasi tidak dapat dikonfirmasi',
      'Sudah dimuat dalam kabar lain',
      'Tidak sesuai kegiatan wilayah',
      'Mengandung data pribadi yang tidak boleh disebarkan',
    ];

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18.r),
          ),
          title: Text(
            actionType == 'cancel'
                ? 'Batalkan Kegiatan?'
                : 'Tolak Penerbitan Kiriman?',
            style: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.bold),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Pilih alasan yang jelas dan sopan. Pengirim akan menerima penjelasan ini di notifikasi:',
                  style: TextStyle(fontSize: 12.sp, color: Colors.grey[600]),
                ),
                SizedBox(height: 10.h),
                DropdownButtonFormField<String>(
                  initialValue: selectedPreset,
                  isExpanded: true,
                  items: presets
                      .map(
                        (p) => DropdownMenuItem(
                          value: p,
                          child: Text(
                            p,
                            style: TextStyle(fontSize: 12.sp),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setDialogState(() => selectedPreset = val);
                    }
                  },
                ),
                SizedBox(height: 10.h),
                TextField(
                  controller: reasonCtrl,
                  maxLines: 3,
                  decoration: InputDecoration(
                    hintText: 'Catatan tambahan (opsional)...',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12.r),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
                foregroundColor: Colors.white,
              ),
              child: Text(
                actionType == 'cancel' ? 'Batalkan Kegiatan' : 'Tolak Kiriman',
              ),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true) return;

    setState(() => _isSubmitting = true);
    final claimRes =
        await _newsService.claimWorkspaceItem(_activeAnnouncementId!);
    if (claimRes['success'] != true) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(claimRes['message'] ?? 'Gagal mengunci kiriman'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    final String fullReason = reasonCtrl.text.trim().isNotEmpty
        ? '$selectedPreset. ${reasonCtrl.text.trim()}'
        : selectedPreset;

    final res = await _newsService.performWorkspaceAction(
      _activeAnnouncementId!,
      token: claimRes['token'] as String,
      revision: claimRes['revision'] as int,
      action: actionType,
      extraData: {'reason': fullReason},
    );

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (res['success'] == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            actionType == 'cancel'
                ? 'Kegiatan telah ditandai dibatalkan.'
                : 'Kiriman telah ditolak dan pengirim telah diberitahu.',
          ),
          backgroundColor: Colors.orange[800],
        ),
      );
      _resetToNewDraft();
      await _fetchWorkspaceItems();
      _tabController.animateTo(1);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['message'] ?? 'Gagal memproses keputusan.'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor = isDark ? Colors.white12 : const Color(0xFFE2E8F0);
    final int minDescLength = widget.contributionToId != null ? 10 : 40;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Column(
          children: [
            Text(
              _postCategory == 'Pengumuman'
                  ? 'Kelola Pengumuman Wilayah'
                  : (_isManager
                      ? 'Ruang Redaksi Kabar Daerah'
                      : 'Kirim Kabar Kegiatan Warga'),
              style: TextStyle(
                color: Colors.white,
                fontSize: 15.5.sp,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 2.h),
            Text(
              _isManager
                  ? 'Editor Resmi Pengurus RT, RW, & Desa'
                  : 'Citizen Journalism Warga Terverifikasi',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.85),
                fontSize: 10.5.sp,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
        backgroundColor: const Color(0xFF2563EB),
        elevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          if (_activeAnnouncementId != null)
            IconButton(
              tooltip: 'Buat Naskah Baru',
              onPressed: _resetToNewDraft,
              icon: const Icon(Icons.add_circle_outline_rounded),
            ),
        ],
        flexibleSpace: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: isDark
                  ? [const Color(0xFF0F172A), const Color(0xFF1E293B)]
                  : [const Color(0xFF2FA2F1), const Color(0xFF0284C7)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
        ),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          indicatorWeight: 3,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          labelStyle: TextStyle(fontSize: 12.5.sp, fontWeight: FontWeight.bold),
          tabs: [
            Tab(
              text: _activeAnnouncementId != null
                  ? 'Edit Kiriman #$_activeAnnouncementId'
                  : 'Tulis Naskah',
            ),
            Tab(
              text: _isManager
                  ? 'Ruang Kelola (${_workspaceItems.length})'
                  : 'Kiriman Saya (${_workspaceItems.length})',
            ),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildEditorTab(isDark, cardBg, borderColor, minDescLength),
          _buildWorkspaceListTab(isDark, cardBg, borderColor),
        ],
      ),
    );
  }

  Widget _buildEditorTab(
    bool isDark,
    Color cardBg,
    Color borderColor,
    int minDescLength,
  ) {
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(18.w),
            physics: const BouncingScrollPhysics(),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. Workflow Status / Info Banner
                  Container(
                    padding: EdgeInsets.all(14.w),
                    decoration: BoxDecoration(
                      color: const Color(0xFF2563EB).withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(16.r),
                      border: Border.all(
                        color: const Color(0xFF2563EB).withValues(alpha: 0.2),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: EdgeInsets.all(8.w),
                          decoration: BoxDecoration(
                            color: const Color(0xFF2563EB)
                                .withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.verified_rounded,
                            size: 18.sp,
                            color: const Color(0xFF2563EB),
                          ),
                        ),
                        SizedBox(width: 12.w),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _activeAnnouncementId != null
                                    ? 'Status: ${_workflowStateLabels[_activeWorkflowState] ?? _activeWorkflowState}'
                                    : (_isManager
                                        ? 'Publikasi Wilayah Resmi'
                                        : 'Bagikan Kegiatan Lingkungan Anda'),
                                style: TextStyle(
                                  fontSize: 13.sp,
                                  fontWeight: FontWeight.bold,
                                  color: isDark
                                      ? Colors.white
                                      : const Color(0xFF0F172A),
                                ),
                              ),
                              SizedBox(height: 3.h),
                              Text(
                                _isManager
                                    ? 'Anda dapat langsung menerbitkan berita/pengumuman wilayah atau meninjau kiriman warga.'
                                    : 'Tulis cerita & unggah foto kegiatan di lingkungan Anda. Admin RT/RW/Desa akan meninjau sebelum terbit.',
                                style: TextStyle(
                                  fontSize: 11.5.sp,
                                  color:
                                      isDark ? Colors.white70 : Colors.black87,
                                  height: 1.35,
                                ),
                              ),
                              if (_rejectionReason != null &&
                                  _rejectionReason!.isNotEmpty) ...[
                                SizedBox(height: 6.h),
                                Text(
                                  'Catatan Peninjau: $_rejectionReason',
                                  style: TextStyle(
                                    fontSize: 11.5.sp,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.redAccent,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  SizedBox(height: 16.h),

                  // 2. Pilihan Jenis Publikasi (Berita vs Pengumuman — Pengumuman khusus Pengurus)
                  if (_isManager && widget.contributionToId == null) ...[
                    Text(
                      'Kategori Publikasi *',
                      style: TextStyle(
                        fontSize: 13.5.sp,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : const Color(0xFF1E293B),
                      ),
                    ),
                    SizedBox(height: 8.h),
                    Row(
                      children: [
                        Expanded(
                          child: _buildCategoryToggle(
                            label: 'Berita Daerah',
                            icon: Icons.newspaper_rounded,
                            isSelected: _postCategory == 'Berita',
                            onTap: () => setState(() {
                              _postCategory = 'Berita';
                              if (_selectedType == 'Pengumuman') {
                                _selectedType = 'Event';
                              }
                            }),
                            cardBg: cardBg,
                            borderColor: borderColor,
                          ),
                        ),
                        SizedBox(width: 10.w),
                        Expanded(
                          child: _buildCategoryToggle(
                            label: 'Pengumuman',
                            icon: Icons.campaign_rounded,
                            isSelected: _postCategory == 'Pengumuman',
                            onTap: () => setState(() {
                              _postCategory = 'Pengumuman';
                              _selectedType = 'Pengumuman';
                            }),
                            cardBg: cardBg,
                            borderColor: borderColor,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 16.h),
                  ],

                  // 3. Jenis Kegiatan (Event, Gotong Royong, Pengumuman)
                  Text(
                    'Jenis Kegiatan *',
                    style: TextStyle(
                      fontSize: 13.5.sp,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : const Color(0xFF1E293B),
                    ),
                  ),
                  SizedBox(height: 8.h),
                  Row(
                    children: _activityTypes.map((cat) {
                      final isSelected = _selectedType == cat['value'];
                      final color = cat['color'] as Color;
                      return Expanded(
                        child: Padding(
                          padding: EdgeInsets.symmetric(horizontal: 3.w),
                          child: InkWell(
                            onTap: () {
                              setState(() {
                                _selectedType = cat['value'] as String;
                              });
                            },
                            borderRadius: BorderRadius.circular(14.r),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: EdgeInsets.symmetric(
                                vertical: 10.h,
                                horizontal: 4.w,
                              ),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? color.withValues(alpha: 0.12)
                                    : cardBg,
                                borderRadius: BorderRadius.circular(14.r),
                                border: Border.all(
                                  color: isSelected ? color : borderColor,
                                  width: isSelected ? 2 : 1,
                                ),
                              ),
                              child: Column(
                                children: [
                                  Icon(
                                    cat['icon'] as IconData,
                                    color: isSelected ? color : Colors.grey,
                                    size: 20.sp,
                                  ),
                                  SizedBox(height: 5.h),
                                  Text(
                                    cat['label'] as String,
                                    textAlign: TextAlign.center,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11.sp,
                                      fontWeight: isSelected
                                          ? FontWeight.bold
                                          : FontWeight.w600,
                                      color: isSelected
                                          ? color
                                          : (isDark
                                              ? Colors.white70
                                              : const Color(0xFF475569)),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),

                  // Sasaran Wilayah Pengumuman (Jika Pengumuman & ada daftar targets)
                  if (_postCategory == 'Pengumuman' &&
                      _targetRegions.isNotEmpty) ...[
                    SizedBox(height: 16.h),
                    Text(
                      'Sasaran Penerima Pengumuman *',
                      style: TextStyle(
                        fontSize: 13.5.sp,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : const Color(0xFF1E293B),
                      ),
                    ),
                    SizedBox(height: 8.h),
                    DropdownButtonFormField<int>(
                      initialValue: _selectedTargetRegionId,
                      isExpanded: true,
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: cardBg,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14.r),
                          borderSide: BorderSide(color: borderColor),
                        ),
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 14.w,
                          vertical: 12.h,
                        ),
                      ),
                      items: _targetRegions.map((reg) {
                        final id =
                            int.tryParse(reg['id']?.toString() ?? '0') ?? 0;
                        final name = reg['name']?.toString() ?? 'Wilayah';
                        final type =
                            (reg['type']?.toString() ?? '').toUpperCase();
                        return DropdownMenuItem<int>(
                          value: id,
                          child: Text(
                            '$name ($type)',
                            style: TextStyle(fontSize: 13.sp),
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      }).toList(),
                      onChanged: (val) {
                        setState(() => _selectedTargetRegionId = val);
                      },
                    ),
                  ],

                  SizedBox(height: 18.h),

                  // 4. Lokasi & Tanggal (Wajib diisi sesuai EditorialService::validateReady)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 11,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Lokasi Kegiatan *',
                              style: TextStyle(
                                fontSize: 13.sp,
                                fontWeight: FontWeight.bold,
                                color: isDark
                                    ? Colors.white
                                    : const Color(0xFF1E293B),
                              ),
                            ),
                            SizedBox(height: 8.h),
                            TextFormField(
                              controller: _locationController,
                              validator: (val) {
                                if (val == null || val.trim().isEmpty) {
                                  return 'Lokasi wajib diisi';
                                }
                                return null;
                              },
                              style: TextStyle(
                                fontSize: 13.sp,
                                color: isDark ? Colors.white : Colors.black87,
                              ),
                              decoration: InputDecoration(
                                hintText: 'Balai Desa / RT 01',
                                prefixIcon: Icon(
                                  Icons.place_rounded,
                                  size: 18.sp,
                                  color: Colors.grey,
                                ),
                                prefixIconConstraints: BoxConstraints(
                                  minWidth: 36.w,
                                  minHeight: 36.h,
                                ),
                                filled: true,
                                fillColor: cardBg,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14.r),
                                  borderSide: BorderSide(color: borderColor),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14.r),
                                  borderSide: BorderSide(color: borderColor),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14.r),
                                  borderSide: const BorderSide(
                                    color: Color(0xFF2563EB),
                                    width: 1.4,
                                  ),
                                ),
                                errorBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14.r),
                                  borderSide: const BorderSide(
                                    color: Color(0xFFDC2626),
                                  ),
                                ),
                                focusedErrorBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14.r),
                                  borderSide: const BorderSide(
                                    color: Color(0xFFDC2626),
                                    width: 1.4,
                                  ),
                                ),
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 10.w,
                                  vertical: 12.h,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(width: 10.w),
                      Expanded(
                        flex: 9,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Waktu Kegiatan *',
                              style: TextStyle(
                                fontSize: 13.sp,
                                fontWeight: FontWeight.bold,
                                color: isDark
                                    ? Colors.white
                                    : const Color(0xFF1E293B),
                              ),
                            ),
                            SizedBox(height: 8.h),
                            InkWell(
                              onTap: _pickDate,
                              borderRadius: BorderRadius.circular(14.r),
                              child: IgnorePointer(
                                child: TextFormField(
                                  controller: _dateController,
                                  validator: (val) {
                                    if (val == null || val.trim().isEmpty) {
                                      return 'Pilih tanggal';
                                    }
                                    return null;
                                  },
                                  style: TextStyle(
                                    fontSize: 13.sp,
                                    color:
                                        isDark ? Colors.white : Colors.black87,
                                  ),
                                  decoration: InputDecoration(
                                    hintText: 'Pilih Tanggal',
                                    prefixIcon: Icon(
                                      Icons.calendar_month_rounded,
                                      size: 18.sp,
                                      color: Colors.grey,
                                    ),
                                    prefixIconConstraints: BoxConstraints(
                                      minWidth: 36.w,
                                      minHeight: 36.h,
                                    ),
                                    filled: true,
                                    fillColor: cardBg,
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(14.r),
                                      borderSide:
                                          BorderSide(color: borderColor),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(14.r),
                                      borderSide:
                                          BorderSide(color: borderColor),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(14.r),
                                      borderSide: const BorderSide(
                                        color: Color(0xFF2563EB),
                                        width: 1.4,
                                      ),
                                    ),
                                    contentPadding: EdgeInsets.symmetric(
                                      horizontal: 10.w,
                                      vertical: 12.h,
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

                  SizedBox(height: 18.h),

                  // 5. Upload Foto Dokumentasi (Multi-Foto s/d 8)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          'Foto Dokumentasi (${_selectedImages.length + _existingServerImages.length}/8)',
                          style: TextStyle(
                            fontSize: 13.5.sp,
                            fontWeight: FontWeight.bold,
                            color:
                                isDark ? Colors.white : const Color(0xFF1E293B),
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _showImageSourcePicker,
                        icon: Icon(Icons.add_a_photo_rounded, size: 16.sp),
                        label: Text(
                          'Tambah Foto',
                          style: TextStyle(fontSize: 12.sp),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 6.h),
                  if (_selectedImages.isNotEmpty ||
                      _existingServerImages.isNotEmpty)
                    SizedBox(
                      height: 110.h,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          ..._existingServerImages.map(
                            (img) => Padding(
                              padding: EdgeInsets.only(right: 10.w),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(12.r),
                                child: CustomCachedImage(
                                  img['url']?.toString() ?? '',
                                  width: 110.w,
                                  height: 110.h,
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                          ),
                          ..._selectedImages.asMap().entries.map((entry) {
                            final idx = entry.key;
                            final file = entry.value;
                            return Padding(
                              padding: EdgeInsets.only(right: 10.w),
                              child: Stack(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(12.r),
                                    child: Image.file(
                                      file,
                                      width: 110.w,
                                      height: 110.h,
                                      fit: BoxFit.cover,
                                    ),
                                  ),
                                  Positioned(
                                    top: 4,
                                    right: 4,
                                    child: InkWell(
                                      onTap: () {
                                        setState(() {
                                          _selectedImages.removeAt(idx);
                                        });
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.all(4),
                                        decoration: const BoxDecoration(
                                          color: Colors.redAccent,
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(
                                          Icons.close_rounded,
                                          size: 14,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                        ],
                      ),
                    )
                  else
                    InkWell(
                      onTap: _showImageSourcePicker,
                      borderRadius: BorderRadius.circular(16.r),
                      child: Container(
                        width: double.infinity,
                        padding: EdgeInsets.symmetric(vertical: 20.h),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(16.r),
                          border: Border.all(color: borderColor),
                        ),
                        child: Column(
                          children: [
                            Icon(
                              Icons.add_photo_alternate_rounded,
                              size: 28.sp,
                              color: const Color(0xFF2563EB),
                            ),
                            SizedBox(height: 6.h),
                            Text(
                              'Pilih Foto Dokumentasi (Bisa Lebih dari 1 Foto)',
                              style: TextStyle(
                                fontSize: 12.5.sp,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF2563EB),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                  SizedBox(height: 18.h),

                  // 6. Bantuan Asisten AI (Susun dari Fakta / Periksa Ejaan)
                  Container(
                    padding: EdgeInsets.all(12.w),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF1E293B)
                          : const Color(0xFFF0F9FF),
                      borderRadius: BorderRadius.circular(14.r),
                      border: Border.all(
                        color: const Color(0xFF0284C7).withValues(alpha: 0.25),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.auto_awesome_rounded,
                              size: 18,
                              color: Color(0xFF0284C7),
                            ),
                            SizedBox(width: 8.w),
                            Expanded(
                              child: Text(
                                'Bantuan Menulis AI SegiDaerah',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5.sp,
                                  fontWeight: FontWeight.bold,
                                  color: isDark
                                      ? Colors.white
                                      : const Color(0xFF0369A1),
                                ),
                              ),
                            ),
                            SizedBox(width: 6.w),
                            TextButton(
                              onPressed: () {
                                setState(() {
                                  _showAiComposeBox = !_showAiComposeBox;
                                });
                              },
                              style: TextButton.styleFrom(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 8.w,
                                  vertical: 4.h,
                                ),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: Text(
                                _showAiComposeBox ? 'Tutup' : 'Buka Panel',
                                style: TextStyle(
                                  fontSize: 11.5.sp,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (_showAiComposeBox) ...[
                          SizedBox(height: 8.h),
                          TextField(
                            controller: _factsController,
                            maxLines: 3,
                            style: TextStyle(fontSize: 12.5.sp),
                            decoration: InputDecoration(
                              hintText:
                                  'Tulis poin singkat: Misal kerja bakti warga RT 01 membersihkan drainase bersama 30 warga...',
                              filled: true,
                              fillColor: cardBg,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12.r),
                                borderSide: BorderSide(color: borderColor),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12.r),
                                borderSide: BorderSide(color: borderColor),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12.r),
                                borderSide: const BorderSide(
                                  color: Color(0xFF0284C7),
                                  width: 1.4,
                                ),
                              ),
                            ),
                          ),
                          SizedBox(height: 8.h),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              onPressed: _isLoadingAi
                                  ? null
                                  : () => _runAiAssistant('compose'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF0284C7),
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10.r),
                                ),
                              ),
                              icon: _isLoadingAi
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.auto_fix_high_rounded,
                                      size: 16,
                                    ),
                              label: const Text(
                                'Buat Judul & Cerita dengan AI',
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                  SizedBox(height: 18.h),

                  // 7. Judul Berita / Pengumuman
                  Text(
                    'Judul ${_postCategory == 'Pengumuman' ? 'Pengumuman' : 'Berita'} *',
                    style: TextStyle(
                      fontSize: 13.5.sp,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : const Color(0xFF1E293B),
                    ),
                  ),
                  SizedBox(height: 8.h),
                  TextFormField(
                    controller: _titleController,
                    validator: (val) {
                      if (val == null || val.trim().isEmpty) {
                        return 'Judul tidak boleh kosong';
                      }
                      if (val.trim().length < 5) {
                        return 'Judul minimal 5 karakter';
                      }
                      return null;
                    },
                    style: TextStyle(
                      fontSize: 13.5.sp,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                    decoration: InputDecoration(
                      hintText:
                          'Contoh: Warga RT 02 Adakan Kerja Bakti Lingkungan',
                      filled: true,
                      fillColor: cardBg,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14.r),
                        borderSide: BorderSide(color: borderColor),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14.r),
                        borderSide: BorderSide(color: borderColor),
                      ),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 16.w,
                        vertical: 14.h,
                      ),
                    ),
                  ),

                  SizedBox(height: 18.h),

                  // 8. Isi Cerita / Pengumuman + Tombol Periksa Ejaan AI
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          'Isi Cerita / Pengumuman Lengkap *',
                          style: TextStyle(
                            fontSize: 13.5.sp,
                            fontWeight: FontWeight.bold,
                            color:
                                isDark ? Colors.white : const Color(0xFF1E293B),
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _isLoadingAi
                            ? null
                            : () => _runAiAssistant('correct'),
                        icon: const Icon(Icons.spellcheck_rounded, size: 16),
                        label: Text(
                          'Periksa Ejaan AI',
                          style: TextStyle(fontSize: 11.5.sp),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 6.h),
                  TextFormField(
                    controller: _descController,
                    maxLines: 8,
                    validator: (val) {
                      if (val == null || val.trim().isEmpty) {
                        return 'Isi naskah tidak boleh kosong';
                      }
                      if (val.trim().length < minDescLength) {
                        return 'Tambahkan penjelasan kegiatan minimal $minDescLength karakter';
                      }
                      return null;
                    },
                    style: TextStyle(
                      fontSize: 13.5.sp,
                      color: isDark ? Colors.white : Colors.black87,
                      height: 1.45,
                    ),
                    decoration: InputDecoration(
                      hintText:
                          'Ceritakan kegiatan, siapa yang terlibat, lokasi, serta rangkaian acaranya (minimal $minDescLength karakter)...',
                      filled: true,
                      fillColor: cardBg,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14.r),
                        borderSide: BorderSide(color: borderColor),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14.r),
                        borderSide: BorderSide(color: borderColor),
                      ),
                      contentPadding: EdgeInsets.all(16.w),
                    ),
                  ),

                  // 9. Panel Keputusan Moderasi (Khusus Pengurus saat memeriksa kiriman)
                  if (_isManager && _activeAnnouncementId != null) ...[
                    SizedBox(height: 18.h),
                    Container(
                      padding: EdgeInsets.all(14.w),
                      decoration: BoxDecoration(
                        color: Colors.redAccent.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(14.r),
                        border: Border.all(
                          color: Colors.redAccent.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.gavel_rounded,
                            color: Colors.redAccent,
                            size: 20,
                          ),
                          SizedBox(width: 10.w),
                          Expanded(
                            child: Text(
                              _activeWorkflowState == 'published'
                                  ? 'Kegiatan batal dilaksanakan?'
                                  : 'Kiriman ini tidak layak terbit?',
                              style: TextStyle(
                                fontSize: 12.5.sp,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: _isSubmitting
                                ? null
                                : () => _showRejectOrCancelDialog(
                                      _activeWorkflowState == 'published'
                                          ? 'cancel'
                                          : 'reject',
                                    ),
                            child: Text(
                              _activeWorkflowState == 'published'
                                  ? 'Batalkan Kegiatan'
                                  : 'Tolak Kiriman',
                              style: const TextStyle(
                                color: Colors.redAccent,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  SizedBox(height: 24.h),
                ],
              ),
            ),
          ),
        ),
        // Bottom Bar: Simpan Draf & Terbitkan / Kirim ke Admin
        Container(
          padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 12.h),
          decoration: BoxDecoration(
            color: cardBg,
            border: Border(top: BorderSide(color: borderColor)),
          ),
          child: SafeArea(
            child: Row(
              children: [
                Expanded(
                  flex: 2,
                  child: SizedBox(
                    height: 48.h,
                    child: OutlinedButton(
                      onPressed: _isSubmitting
                          ? null
                          : () => _submitNews(saveAsDraft: true),
                      style: OutlinedButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14.r),
                        ),
                      ),
                      child: Text(
                        'Simpan Draf',
                        style: TextStyle(
                          fontSize: 12.5.sp,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(width: 10.w),
                Expanded(
                  flex: 3,
                  child: SizedBox(
                    height: 48.h,
                    child: ElevatedButton(
                      onPressed: _isSubmitting
                          ? null
                          : () => _submitNews(saveAsDraft: false),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF2563EB),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14.r),
                        ),
                      ),
                      child: _isSubmitting
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: Colors.white,
                              ),
                            )
                          : Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.send_rounded, size: 17),
                                SizedBox(width: 6.w),
                                Flexible(
                                  child: Text(
                                    _canPublishActive
                                        ? 'Periksa & Terbitkan'
                                        : 'Kirim ke Admin',
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13.5.sp,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCategoryToggle({
    required String label,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
    required Color cardBg,
    required Color borderColor,
  }) {
    const activeColor = Color(0xFF2563EB);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12.r),
      child: Container(
        padding: EdgeInsets.symmetric(vertical: 11.h, horizontal: 10.w),
        decoration: BoxDecoration(
          color: isSelected ? activeColor.withValues(alpha: 0.12) : cardBg,
          borderRadius: BorderRadius.circular(12.r),
          border: Border.all(
            color: isSelected ? activeColor : borderColor,
            width: isSelected ? 1.8 : 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 17.sp,
              color: isSelected ? activeColor : Colors.grey,
            ),
            SizedBox(width: 6.w),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5.sp,
                  fontWeight: FontWeight.bold,
                  color: isSelected ? activeColor : Colors.grey[700],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWorkspaceListTab(
    bool isDark,
    Color cardBg,
    Color borderColor,
  ) {
    final stateFilters = <Map<String, String>>[
      {'value': '', 'label': 'Semua'},
      {'value': 'draft', 'label': 'Draf'},
      {'value': 'pending', 'label': 'Menunggu Admin'},
      {'value': 'review', 'label': 'Diperiksa'},
      {'value': 'published', 'label': 'Terbit'},
      {'value': 'rejected', 'label': 'Ditolak'},
    ];

    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(16.w, 14.h, 16.w, 10.h),
          child: TextField(
            controller: _workspaceSearchController,
            onSubmitted: (_) => _fetchWorkspaceItems(),
            decoration: InputDecoration(
              hintText: 'Cari judul kiriman...',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: IconButton(
                icon: const Icon(Icons.refresh_rounded),
                onPressed: _fetchWorkspaceItems,
              ),
              filled: true,
              fillColor: cardBg,
              contentPadding: EdgeInsets.symmetric(
                horizontal: 14.w,
                vertical: 10.h,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14.r),
                borderSide: BorderSide(color: borderColor),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14.r),
                borderSide: BorderSide(color: borderColor),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14.r),
                borderSide: const BorderSide(
                  color: Color(0xFF2563EB),
                  width: 1.4,
                ),
              ),
            ),
          ),
        ),
        SizedBox(
          height: 36.h,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            padding: EdgeInsets.symmetric(horizontal: 16.w),
            itemCount: stateFilters.length,
            separatorBuilder: (_, _) => SizedBox(width: 8.w),
            itemBuilder: (ctx, i) {
              final f = stateFilters[i];
              final selected = _selectedStateFilter == f['value'];
              return ChoiceChip(
                showCheckmark: false,
                label: Text(
                  f['label']!,
                  style: TextStyle(
                    fontSize: 11.5.sp,
                    fontWeight: FontWeight.w600,
                    color: selected
                        ? Colors.white
                        : (isDark ? Colors.white70 : const Color(0xFF334155)),
                  ),
                ),
                selected: selected,
                backgroundColor: cardBg,
                selectedColor: const Color(0xFF2563EB),
                side: BorderSide(
                  color: selected ? const Color(0xFF2563EB) : borderColor,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10.r),
                ),
                onSelected: (_) {
                  setState(() => _selectedStateFilter = f['value']!);
                  _fetchWorkspaceItems();
                },
              );
            },
          ),
        ),
        SizedBox(height: 8.h),
        Expanded(
          child: _isLoadingWorkspace
              ? const Center(child: CircularProgressIndicator())
              : _workspaceItems.isEmpty
                  ? Center(
                      child: SingleChildScrollView(
                        padding: EdgeInsets.all(24.w),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 64.w,
                              height: 64.w,
                              decoration: BoxDecoration(
                                color: const Color(0xFF2563EB)
                                    .withValues(alpha: 0.10),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.article_outlined,
                                size: 30.sp,
                                color: const Color(0xFF2563EB),
                              ),
                            ),
                            SizedBox(height: 14.h),
                            Text(
                              'Belum ada kiriman kabar/pengumuman dalam daftar ini.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13.5.sp,
                                fontWeight: FontWeight.w700,
                                color: isDark
                                    ? Colors.white
                                    : const Color(0xFF1E293B),
                              ),
                            ),
                            SizedBox(height: 6.h),
                            Text(
                              'Mulai tulis laporan kegiatan desa atau gotong royong di tab Tulis Naskah.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12.sp,
                                color: Colors.grey[600],
                                height: 1.4,
                              ),
                            ),
                            SizedBox(height: 16.h),
                            ElevatedButton.icon(
                              onPressed: () => _tabController.animateTo(0),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF2563EB),
                                foregroundColor: Colors.white,
                                elevation: 0,
                                padding: EdgeInsets.symmetric(
                                  horizontal: 18.w,
                                  vertical: 10.h,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12.r),
                                ),
                              ),
                              icon: Icon(Icons.edit_note_rounded, size: 18.sp),
                              label: Text(
                                'Tulis Naskah Sekarang',
                                style: TextStyle(
                                  fontSize: 12.5.sp,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _fetchWorkspaceItems,
                      child: ListView.builder(
                        padding: EdgeInsets.symmetric(
                          horizontal: 16.w,
                          vertical: 8.h,
                        ),
                        itemCount: _workspaceItems.length,
                        itemBuilder: (ctx, idx) {
                          final item = _workspaceItems[idx];
                          final id =
                              int.tryParse(item['id']?.toString() ?? '0') ?? 0;
                          final state = item['state']?.toString() ?? 'draft';
                          final stateLabel =
                              _workflowStateLabels[state] ?? state;
                          final category =
                              item['category']?.toString() ?? 'Berita';
                          final author = item['author']?.toString() ?? 'Warga';
                          final editor = item['editor']?.toString();

                          return Card(
                            color: cardBg,
                            margin: EdgeInsets.only(bottom: 10.h),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14.r),
                              side: BorderSide(color: borderColor),
                            ),
                            child: ListTile(
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 14.w,
                                vertical: 8.h,
                              ),
                              onTap: id > 0
                                  ? () => _loadExistingItemIntoEditor(id)
                                  : null,
                              title: Text(
                                item['title']?.toString() ?? 'Draf tanpa judul',
                                style: TextStyle(
                                  fontSize: 13.5.sp,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SizedBox(height: 4.h),
                                  Text(
                                    '$category • Pengirim: $author',
                                    style: TextStyle(fontSize: 11.5.sp),
                                  ),
                                  SizedBox(height: 4.h),
                                  Text(
                                    stateLabel,
                                    style: TextStyle(
                                      fontSize: 11.5.sp,
                                      fontWeight: FontWeight.w700,
                                      color: state == 'published'
                                          ? const Color(0xFF10B981)
                                          : (state == 'rejected' ||
                                                  state == 'cancelled'
                                              ? Colors.redAccent
                                              : const Color(0xFF2563EB)),
                                    ),
                                  ),
                                  if (editor != null && editor.isNotEmpty)
                                    Text(
                                      'Sedang diedit oleh: $editor',
                                      style: TextStyle(
                                        fontSize: 11.sp,
                                        color: Colors.amber[800],
                                      ),
                                    ),
                                ],
                              ),
                              trailing: const Icon(
                                Icons.arrow_forward_ios_rounded,
                                size: 15,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
        ),
      ],
    );
  }
}
