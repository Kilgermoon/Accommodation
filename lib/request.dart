// lib/request.dart
import 'package:flutter/material.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_auth/firebase_auth.dart'; // Needed to fetch user details
import 'package:intl/intl.dart';

class RequestTourPage extends StatefulWidget {
  final Map<String, dynamic> property;
  final String currentUserId;

  const RequestTourPage({
    super.key,
    required this.property,
    required this.currentUserId,
  });

  @override
  State<RequestTourPage> createState() => _RequestTourPageState();
}

class _RequestTourPageState extends State<RequestTourPage> {
  final _formKey = GlobalKey<FormState>();
  
  DateTime? _selectedDate;
  TimeOfDay? _selectedTime;
  String _message = '';

  bool _isLoading = false;

  final DatabaseReference _requestsRef = FirebaseDatabase.instance.ref('property_requests');

  Future<void> _submitRequest() async {
    if (_selectedDate == null || _selectedTime == null) {
      _showSnackbar('Please select a preferred date and time for the tour.');
      return;
    }

    if (_formKey.currentState!.validate()) {
      _formKey.currentState!.save();
      
      setState(() => _isLoading = true);
      
      // Get current logged-in user details for the request
      final currentUser = FirebaseAuth.instance.currentUser;
      final requesterName = currentUser?.displayName?.isNotEmpty == true 
          ? currentUser!.displayName!
          : currentUser?.email?.split('@').first ?? 'Anonymous User'; // Use username from email if display name is missing


      // Combine date and time
      final selectedDateTime = DateTime(
        _selectedDate!.year,
        _selectedDate!.month,
        _selectedDate!.day,
        _selectedTime!.hour,
        _selectedTime!.minute,
      );

      final propertyId = widget.property['id'] ?? 'unknown_property';
      final propertyOwnerId = widget.property['ownerId'] ?? 'unknown_owner';
      final propertyTitle = widget.property['title'] ?? 'Untitled Property';

      final newRequest = {
        'requesterId': widget.currentUserId,
        'requesterName': requesterName, // Now storing the logged-in user's name
        'propertyId': propertyId,
        'ownerId': propertyOwnerId,
        'propertyTitle': propertyTitle,
        'preferredDateTime': selectedDateTime.toIso8601String(),
        'message': _message,
        'status': 'Pending', // Pending, Confirmed, Rejected, Completed
        'timestamp': ServerValue.timestamp,
      };

      try {
        await _requestsRef.child(propertyId).push().set(newRequest);
        
        if (mounted) {
          _showSnackbar('Tour request submitted successfully!');
          Navigator.of(context).pop();
        }
      } catch (e) {
        if (mounted) {
          _showSnackbar('Failed to submit request: $e');
          setState(() => _isLoading = false);
        }
      }
    }
  }

  Future<void> _selectDate(BuildContext context) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? DateTime.now(),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 90)), 
      builder: (context, child) => Theme(
        data: ThemeData.light().copyWith(
          colorScheme: const ColorScheme.light(primary: Colors.orange, onPrimary: Colors.white, onSurface: Colors.black87),
          dialogBackgroundColor: Colors.white,
        ),
        child: child!,
      ),
    );
    if (picked != null && picked != _selectedDate) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _selectTime(BuildContext context) async {
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime ?? TimeOfDay.now(),
      builder: (context, child) => Theme(
        data: ThemeData.light().copyWith(
          colorScheme: const ColorScheme.light(primary: Colors.orange, onPrimary: Colors.white, onSurface: Colors.black87),
          dialogBackgroundColor: Colors.white,
        ),
        child: child!,
      ),
    );
    if (picked != null && picked != _selectedTime) {
      setState(() => _selectedTime = picked);
    }
  }

  void _showSnackbar(String msg) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), duration: const Duration(seconds: 2)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: Colors.black87,
        elevation: 1,
        title: Text('Request Tour', style: GoogleFonts.lato(fontWeight: FontWeight.bold)),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Tour Request for: ${widget.property['title']}',
                style: GoogleFonts.poppins(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.black87),
              ),
              const SizedBox(height: 8),
              Text(
                'Your request will be sent using your logged-in user details (${FirebaseAuth.instance.currentUser?.displayName ?? FirebaseAuth.instance.currentUser?.email}).',
                style: GoogleFonts.lato(fontSize: 15, color: Colors.grey[600]),
              ),
              const SizedBox(height: 30),

              Text('Preferred Tour Time', style: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.w600)),
              const SizedBox(height: 15),

              Row(
                children: [
                  Expanded(
                    child: _buildClassicDateTimeButton(
                      context,
                      FeatherIcons.calendar,
                      _selectedDate == null ? 'Select Date' : DateFormat('EEE, MMM d').format(_selectedDate!),
                      () => _selectDate(context),
                    ),
                  ),
                  const SizedBox(width: 15),
                  Expanded(
                    child: _buildClassicDateTimeButton(
                      context,
                      FeatherIcons.clock,
                      _selectedTime?.format(context) ?? 'Select Time',
                      () => _selectTime(context),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 30),

              _buildMessageField(
                'Additional Message (optional)',
                (val) => _message = val ?? '',
              ),
              const SizedBox(height: 40),

              SizedBox(
                width: double.infinity,
                height: 55,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _submitRequest,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.orange,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                    elevation: 5,
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : Text(
                          'Submit Tour Request',
                          style: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.w600),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMessageField(String label, void Function(String?) onSaved) {
    return TextFormField(
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: const Icon(FeatherIcons.messageSquare, color: Colors.orange),
        alignLabelWithHint: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
        fillColor: Colors.grey[100],
        filled: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 16, horizontal: 10),
      ),
      maxLines: 4,
      style: GoogleFonts.lato(color: Colors.black87),
      onSaved: onSaved,
    );
  }

  // Updated classic style button for date/time
  Widget _buildClassicDateTimeButton(
    BuildContext context,
    IconData icon,
    String value,
    VoidCallback onTap,
  ) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            spreadRadius: 1,
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 15),
            decoration: BoxDecoration(
              border: Border.all(color: Colors.grey[300]!),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(icon, color: Colors.orange, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    value,
                    style: GoogleFonts.lato(fontSize: 15, color: Colors.black87, fontWeight: FontWeight.w500),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}