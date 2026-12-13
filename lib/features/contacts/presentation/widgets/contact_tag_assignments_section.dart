import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../domain/entities/contact_tag.dart';
import '../controllers/contact_tags_controller.dart';

class ContactTagAssignmentsSection extends StatefulWidget {
  const ContactTagAssignmentsSection({
    super.key,
    required this.contactId,
  });

  final String contactId;

  @override
  State<ContactTagAssignmentsSection> createState() =>
      _ContactTagAssignmentsSectionState();
}

class _ContactTagAssignmentsSectionState
    extends State<ContactTagAssignmentsSection> {
  List<ContactTag> _tags = [];
  Set<String> _assignedIds = {};
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final controller = context.read<ContactTagsController>();
      final results = await Future.wait([
        controller.load(),
        controller.getTagsForContact(widget.contactId),
      ]);
      if (!mounted) return;
      setState(() {
        _tags = controller.tags;
        _assignedIds = (results[1] as List<ContactTag>)
            .map((tag) => tag.id)
            .toSet();
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _toggle(ContactTag tag, bool assigned) async {
    final previous = _assignedIds.contains(tag.id);
    setState(() {
      if (assigned) {
        _assignedIds.add(tag.id);
      } else {
        _assignedIds.remove(tag.id);
      }
    });
    try {
      await context.read<ContactTagsController>().setAssignment(
            contactId: widget.contactId,
            tagId: tag.id,
            assigned: assigned,
          );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        if (previous) {
          _assignedIds.add(tag.id);
        } else {
          _assignedIds.remove(tag.id);
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),
        Text(
          strings.isArabic ? 'التصنيفات' : 'Tags',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        if (_loading)
          const Center(child: CircularProgressIndicator())
        else if (_error != null)
          Text(_error!)
        else if (_tags.isEmpty)
          Text(strings.isArabic
              ? 'أضف تصنيفات من صفحة التصنيفات أولاً'
              : 'Create tags from the Tags screen first')
        else
          Card(
            child: Column(
              children: _tags
                  .map(
                    (tag) => CheckboxListTile(
                      value: _assignedIds.contains(tag.id),
                      title: Text(tag.name),
                      secondary: Icon(
                        Icons.label_outline_rounded,
                        color: tag.colorValue == null
                            ? null
                            : Color(tag.colorValue!),
                      ),
                      controlAffinity: ListTileControlAffinity.trailing,
                      onChanged: (value) => _toggle(tag, value ?? false),
                    ),
                  )
                  .toList(growable: false),
            ),
          ),
      ],
    );
  }
}
