import 'dart:io' show SocketException;

bool isSocketFailure(Object error) => error is SocketException;
