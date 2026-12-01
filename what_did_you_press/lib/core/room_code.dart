/// Text of the QR code that invites a player to room [code].
String roomQrData(String code) => 'wdyp:$code';

/// Room code in a scanned QR text, or null if it is not one of ours.
String? parseRoomQr(String? text) =>
    RegExp(r'^(?:wdyp:)?(\d{6})$').firstMatch(text?.trim() ?? '')?.group(1);
