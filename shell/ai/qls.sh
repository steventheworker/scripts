function qls() {
  q --list-chats && echo \"\ndelete chat: qrm <chat>\ndelete all chats: qls | xargs rm\"
}
