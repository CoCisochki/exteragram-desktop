part of '../chat_store.dart';

extension ChatStoreSocial on ChatStore {
  void setPeerMuted(int peerId, bool muted) {
    bridge.setPeerMuted(peerId, muted);
  }

  void loadContacts() => bridge.loadContacts();

  void createGroup(String title, List<int> peerIds) {
    bridge.createGroup(<String, dynamic>{
      'title': title,
      'peerIds': peerIds.map((e) => '$e').toList(growable: false),
    });
  }

  void createChannel(
    String title, {
    String about = '',
    bool isGroup = false,
    bool isForum = false,
  }) {
    bridge.createChannel(<String, dynamic>{
      'title': title,
      'about': about,
      'isGroup': isGroup,
      'isForum': isForum,
    });
  }

  void addContact({
    required String phone,
    required String firstName,
    String lastName = '',
  }) {
    bridge.addContact(<String, dynamic>{
      'phone': phone,
      'firstName': firstName,
      'lastName': lastName,
    });
  }
}
