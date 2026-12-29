import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import '../../shared/widgets/page_header.dart';
import '../search/search_page.dart';

class StudioAnimePage extends StatelessWidget {
  const StudioAnimePage(this.core, this.id, this.name, {super.key});

  final CoreCall core;
  final int id;
  final String name;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: PageHeader(name),
    body: SafeArea(
      top: false,
      child: SearchPage(
        core,
        initialFilters: {
          'studio_ids': [id],
        },
        showCatalogFilters: false,
      ),
    ),
  );
}
