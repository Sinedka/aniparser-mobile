typedef RecordData = Map<String, dynamic>;
typedef CoreCall = Future<dynamic> Function(String method, RecordData args);

List<RecordData> rows(dynamic data) => (data as List).cast<RecordData>();
