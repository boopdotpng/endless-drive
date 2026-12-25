// Minimal GDExtension: exposes static PadTriggers.set_trigger() so GDScript can use the
// DualSense adaptive triggers through Apple's GameController framework (Godot has no API for them).
#import <GameController/GameController.h>
#include "gdextension_interface.h"
#include <string.h>

static GDExtensionInterfaceGetProcAddress gpa;
static GDExtensionClassLibraryPtr lib;
static GDExtensionInterfaceStringNameNewWithLatin1Chars sn_new;
static GDExtensionInterfaceStringNewWithLatin1Chars s_new;
static GDExtensionTypeFromVariantConstructorFunc to_float, to_int;
static GDExtensionVariantFromTypeConstructorFunc from_bool;
typedef struct { uint64_t v[1]; } Name;

static GCDualSenseGamepad *pad(void) {
  for (GCController *c in GCController.controllers)
    if ([c.extendedGamepad isKindOfClass:GCDualSenseGamepad.class]) return (GCDualSenseGamepad *)c.extendedGamepad;
  return nil;
}

// side 0 left (brake), 1 right (throttle). mode 0 off, 1 slope a..1 from b to c, 2 vibration from a, amplitude b, c Hz.
static GDExtensionBool apply(int64_t side, int64_t mode, double a, double b, double c) {
  if (@available(macOS 12.3, *)) {
    GCDualSenseGamepad *p = pad();
    if (!p) return 0;
    GCDualSenseAdaptiveTrigger *t = side ? p.rightTrigger : p.leftTrigger;
    if (mode == 1) [t setModeSlopeFeedbackWithStartPosition:a endPosition:1.0 startStrength:b endStrength:c];
    else if (mode == 2) [t setModeVibrationWithStartPosition:a amplitude:b frequency:c / 255.0];
    else [t setModeOff];
    return 1;
  }
  return 0;
}

static void call(void *u, GDExtensionClassInstancePtr i, const GDExtensionConstVariantPtr *args, GDExtensionInt n, GDExtensionVariantPtr ret, GDExtensionCallError *err) {
  if (n != 5) { err->error = n < 5 ? GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS : GDEXTENSION_CALL_ERROR_TOO_MANY_ARGUMENTS; err->expected = 5; return; }
  int64_t s, m; double v[3];
  to_int(&s, (void *)args[0]); to_int(&m, (void *)args[1]);
  for (int k = 0; k < 3; k++) to_float(&v[k], (void *)args[2 + k]);
  GDExtensionBool ok = apply(s, m, v[0], v[1], v[2]);
  from_bool(ret, &ok);
  err->error = GDEXTENSION_CALL_OK;
}
static void ptrcall(void *u, GDExtensionClassInstancePtr i, const GDExtensionConstTypePtr *a, GDExtensionTypePtr ret) {
  *(GDExtensionBool *)ret = apply(*(int64_t *)a[0], *(int64_t *)a[1], *(double *)a[2], *(double *)a[3], *(double *)a[4]);
}

static void init(void *u, GDExtensionInitializationLevel level) {
  if (level != GDEXTENSION_INITIALIZATION_SCENE) return;
  static Name cls, parent, method, none, names[5]; static uint64_t empty[1];
  sn_new(&cls, "PadTriggers", 1); sn_new(&parent, "RefCounted", 1); sn_new(&method, "set_trigger", 1); sn_new(&none, "", 1);
  s_new(&empty, "");
  GDExtensionClassCreationInfo4 ci; memset(&ci, 0, sizeof ci);
  ci.is_abstract = 1; ci.is_exposed = 1;
  ((GDExtensionInterfaceClassdbRegisterExtensionClass4)gpa("classdb_register_extension_class4"))(lib, &cls, &parent, &ci);
  const char *arg[5] = {"side", "mode", "a", "b", "c"};
  GDExtensionPropertyInfo info[5], ret; GDExtensionClassMethodArgumentMetadata meta[5];
  for (int k = 0; k < 5; k++) {
    sn_new(&names[k], arg[k], 1);
    info[k] = (GDExtensionPropertyInfo){k < 2 ? GDEXTENSION_VARIANT_TYPE_INT : GDEXTENSION_VARIANT_TYPE_FLOAT, &names[k], &none, 0, &empty, 6};
    meta[k] = GDEXTENSION_METHOD_ARGUMENT_METADATA_NONE;
  }
  ret = (GDExtensionPropertyInfo){GDEXTENSION_VARIANT_TYPE_BOOL, &none, &none, 0, &empty, 6};
  GDExtensionClassMethodInfo mi; memset(&mi, 0, sizeof mi);
  mi.name = &method; mi.call_func = call; mi.ptrcall_func = ptrcall;
  mi.method_flags = GDEXTENSION_METHOD_FLAG_NORMAL | GDEXTENSION_METHOD_FLAG_STATIC;
  mi.has_return_value = 1; mi.return_value_info = &ret; mi.argument_count = 5; mi.arguments_info = info; mi.arguments_metadata = meta;
  ((GDExtensionInterfaceClassdbRegisterExtensionClassMethod)gpa("classdb_register_extension_class_method"))(lib, &cls, &mi);
}
static void deinit(void *u, GDExtensionInitializationLevel level) {
  if (level != GDEXTENSION_INITIALIZATION_SCENE) return;
  apply(0, 0, 0, 0, 0); apply(1, 0, 0, 0, 0);
  Name cls; sn_new(&cls, "PadTriggers", 1);
  ((GDExtensionInterfaceClassdbUnregisterExtensionClass)gpa("classdb_unregister_extension_class"))(lib, &cls);
}

__attribute__((visibility("default"))) GDExtensionBool pad_triggers_init(GDExtensionInterfaceGetProcAddress g, GDExtensionClassLibraryPtr l, GDExtensionInitialization *r) {
  gpa = g; lib = l;
  sn_new = (GDExtensionInterfaceStringNameNewWithLatin1Chars)g("string_name_new_with_latin1_chars");
  s_new = (GDExtensionInterfaceStringNewWithLatin1Chars)g("string_new_with_latin1_chars");
  GDExtensionInterfaceGetVariantToTypeConstructor to = (GDExtensionInterfaceGetVariantToTypeConstructor)g("get_variant_to_type_constructor");
  to_float = to(GDEXTENSION_VARIANT_TYPE_FLOAT); to_int = to(GDEXTENSION_VARIANT_TYPE_INT);
  from_bool = ((GDExtensionInterfaceGetVariantFromTypeConstructor)g("get_variant_from_type_constructor"))(GDEXTENSION_VARIANT_TYPE_BOOL);
  r->minimum_initialization_level = GDEXTENSION_INITIALIZATION_SCENE;
  r->initialize = init; r->deinitialize = deinit;
  return 1;
}
