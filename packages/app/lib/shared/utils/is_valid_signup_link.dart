import 'package:hollybike/app/holly_link.dart';

bool isValidSignupLink(String? link) =>
    HollyLink.parse(link)?.target == LinkTarget.invitation;
