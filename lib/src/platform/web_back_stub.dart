// Not the web: the system back button already walks the navigator stack.
bool get webBackSupported => false;

void webBackInit(void Function() onSystemBack) {}

void webBackPushed() {}

void webBackPopped() {}
