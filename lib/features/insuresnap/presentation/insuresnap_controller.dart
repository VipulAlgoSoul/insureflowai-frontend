import '../../../core/data/paged.dart';
import '../data/insuresnap_repository.dart';
import '../domain/inspection.dart';

class InsuresnapController extends PagedListController<Inspection> {
  InsuresnapController(this.repo);

  final InsuresnapRepository repo;

  String status = '';
  Map<String, int> kpis = const {};
  bool canCreate = false;
  bool linkCreationClosed = false;
  String cutoffMessage = '';
  List<Choice> vehicleTypes = const [];
  List<Choice> statusChoices = const [];

  @override
  Future<PageResult<Inspection>> fetchPage(int page) =>
      repo.list(page: page, status: status);

  @override
  void onFirstPage(PageResult<Inspection> result) {
    final x = result.extra;
    kpis = asCounts(x['kpis']);
    canCreate = x['can_create'] == true;
    linkCreationClosed = x['link_creation_closed'] == true;
    cutoffMessage = asString(x['link_cutoff_message']);
    vehicleTypes = Choice.listFrom(x['vehicle_type_choices']);
    statusChoices = Choice.listFrom(x['status_choices']);
  }

  void filterStatus(String s) {
    status = s;
    load(silent: true);
  }

  Future<Inspection> create({
    required String customerName,
    required String customerMobile,
    required String registrationNumber,
    required String customerEmail,
    required String vehicleType,
  }) async {
    final created = await repo.create(
      customerName: customerName,
      customerMobile: customerMobile,
      registrationNumber: registrationNumber,
      customerEmail: customerEmail,
      vehicleType: vehicleType,
    );
    await load(silent: true);
    return created;
  }
}
