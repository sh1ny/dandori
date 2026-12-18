/// Neutral domain types and storage/terminal interfaces shared across the
/// library without circular imports.
library;

typedef Fields = Map<String, Object?>;
typedef Item = ({Fields fields, String title, Map<String, String> sections});
typedef Stored = ({Item item, String revision, List<String> changed});
typedef Result = ({int code, String out, String err});

abstract interface class Terminal {
  bool get interactive;
  Future<String?> confirm(String prompt);
}

abstract interface class Store {
  Future<T> locked<T>(Future<T> Function(Snapshot) use);
}

abstract interface class Snapshot {
  Iterable<Stored> list();
  Stored? get(String id);
  Future<Stored> create(Item item);
  Future<Stored> replace(String id, String expectedRevision, Item item);
}
