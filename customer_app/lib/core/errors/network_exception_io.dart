import 'dart:io';

bool isNetworkUnreachable(Object error) =>
    error is SocketException || error is HttpException;
