#pragma once

// A paintable tracks the lower layer without capturing the window or the
// material itself. GTK invalidates it when the underlying content changes.
typedef struct {
  GtkBox parent;
  GdkPaintable *backdrop;
  float blur;
  float radius;
} OmniMaterial;
typedef GtkBoxClass OmniMaterialClass;
G_DEFINE_TYPE(OmniMaterial, omni_material, GTK_TYPE_BOX)

static gboolean omni_reduce_transparency(void) {
  const char *value = g_getenv("OMNIUI_ADWAITA_REDUCE_TRANSPARENCY");
  return (value && strcmp(value, "1") == 0) ||
         adw_style_manager_get_high_contrast(adw_style_manager_get_default());
}

static void omni_material_map(GtkWidget *widget) {
  if (omni_reduce_transparency()) gtk_widget_add_css_class(widget, "omni-solid-material");
  else gtk_widget_remove_css_class(widget, "omni-solid-material");
  GTK_WIDGET_CLASS(omni_material_parent_class)->map(widget);
  OmniMaterial *surface = (OmniMaterial *)widget;
  for (GtkWidget *layer = widget; layer; layer = gtk_widget_get_parent(layer)) {
    GtkWidget *parent = gtk_widget_get_parent(layer);
    if (!GTK_IS_OVERLAY(parent)) continue;
    GtkWidget *base = gtk_overlay_get_child(GTK_OVERLAY(parent));
    if (!base || base == layer) continue;
    surface->backdrop = gtk_widget_paintable_new(base);
    g_signal_connect_swapped(surface->backdrop, "invalidate-contents", G_CALLBACK(gtk_widget_queue_draw), widget);
    break;
  }
}

static void omni_material_unmap(GtkWidget *widget) {
  g_clear_object(&((OmniMaterial *)widget)->backdrop);
  GTK_WIDGET_CLASS(omni_material_parent_class)->unmap(widget);
}

static void omni_material_snapshot(GtkWidget *widget, GtkSnapshot *snapshot) {
  OmniMaterial *surface = (OmniMaterial *)widget;
  GtkWidget *base = surface->backdrop ?
    gtk_widget_paintable_get_widget(GTK_WIDGET_PAINTABLE(surface->backdrop)) : NULL;
  float width = gtk_widget_get_width(widget), height = gtk_widget_get_height(widget);
  graphene_point_t offset;
  if (base && width > 0 && height > 0 && !omni_reduce_transparency() &&
      gtk_widget_compute_point(base, widget, &GRAPHENE_POINT_INIT(0, 0), &offset)) {
    GskRoundedRect bounds;
    gsk_rounded_rect_init_from_rect(&bounds, &GRAPHENE_RECT_INIT(0, 0, width, height),
                                   MIN(surface->radius, MIN(width, height) / 2));
    gtk_snapshot_push_rounded_clip(snapshot, &bounds);
    gtk_snapshot_push_blur(snapshot, surface->blur);
    gtk_snapshot_save(snapshot);
    gtk_snapshot_translate(snapshot, &offset);
    gdk_paintable_snapshot(surface->backdrop, snapshot, gtk_widget_get_width(base), gtk_widget_get_height(base));
    gtk_snapshot_restore(snapshot);
    gtk_snapshot_pop(snapshot);
    // Restore the theme tint over the blurred pixels, before drawing children.
    G_GNUC_BEGIN_IGNORE_DEPRECATIONS
    gtk_snapshot_render_background(snapshot, gtk_widget_get_style_context(widget), 0, 0, width, height);
    G_GNUC_END_IGNORE_DEPRECATIONS
    gtk_snapshot_pop(snapshot);
  }
  GTK_WIDGET_CLASS(omni_material_parent_class)->snapshot(widget, snapshot);
}

static void omni_material_class_init(OmniMaterialClass *klass) {
  GtkWidgetClass *widget = GTK_WIDGET_CLASS(klass);
  widget->map = omni_material_map;
  widget->unmap = omni_material_unmap;
  widget->snapshot = omni_material_snapshot;
}

static void omni_material_init(OmniMaterial *surface) {
  surface->blur = 16;
  surface->radius = 10;
}

static GtkWidget *omni_frame_box(const char *classes, int spacing) {
  if (!classes || (!strstr(classes, "omni-bg-material-") && !strstr(classes, "omni-glass")))
    return gtk_box_new(GTK_ORIENTATION_VERTICAL, spacing);
  OmniMaterial *surface = g_object_new(omni_material_get_type(), "orientation", GTK_ORIENTATION_VERTICAL,
                                       "spacing", spacing, NULL);
  if (strstr(classes, "ultra-thin") || strstr(classes, "glass-clear")) surface->blur = 6;
  else if (strstr(classes, "-thin")) surface->blur = 10;
  else if (strstr(classes, "ultra-thick")) surface->blur = 28;
  else if (strstr(classes, "-thick")) surface->blur = 22;
  if (strstr(classes, "omni-capsule")) surface->radius = G_MAXFLOAT;
  else if (strstr(classes, "omni-glass")) surface->radius = 14;
  else if (strstr(classes, "-bar") || strstr(classes, "-background")) surface->radius = 0;
  const char *radius = strstr(classes, "omni-radius-");
  if (radius) surface->radius = g_ascii_strtod(radius + strlen("omni-radius-"), NULL) / 100.0;
  return GTK_WIDGET(surface);
}

// KWin and other X11 compositors use an empty CARDINAL list for the full
// window. GTK may be built without X11, so keep the backend optional.
#if defined(__linux__) && defined(GDK_WINDOWING_X11) && __has_include(<X11/Xatom.h>)
#include <gdk/x11/gdkx.h>
#include <X11/Xatom.h>
#pragma weak XInternAtom
#pragma weak XChangeProperty
#pragma weak XDeleteProperty
static void omni_request_window_blur(GtkWindow *window, gboolean enabled) {
  GdkSurface *surface = gtk_native_get_surface(GTK_NATIVE(window));
  G_GNUC_BEGIN_IGNORE_DEPRECATIONS
  if (!GDK_IS_X11_SURFACE(surface) || !XInternAtom || !XChangeProperty || !XDeleteProperty) return;
  Display *display = gdk_x11_display_get_xdisplay(gdk_surface_get_display(surface));
  Window xid = gdk_x11_surface_get_xid(surface);
  G_GNUC_END_IGNORE_DEPRECATIONS
  Atom blur = XInternAtom(display, "_KDE_NET_WM_BLUR_BEHIND_REGION", False);
  if (enabled) XChangeProperty(display, xid, blur, XA_CARDINAL, 32, PropModeReplace, NULL, 0);
  else XDeleteProperty(display, xid, blur);
}
#else
static void omni_request_window_blur(GtkWindow *window, gboolean enabled) {}
#endif

// Only windows containing a translucent sidebar opt into desktop composition.
static void omni_side_visibility(GtkWidget *side, gpointer mapped) {
  GtkRoot *root = gtk_widget_get_root(side);
  if (!GTK_IS_WINDOW(root)) return;
  int count = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(root), "omni-side-count"));
  count = MAX(0, count + (mapped ? 1 : -1));
  g_object_set_data(G_OBJECT(root), "omni-side-count", GINT_TO_POINTER(count));
  gboolean enabled = count && !omni_reduce_transparency() && gdk_display_is_composited(gtk_widget_get_display(side));
  if (enabled == gtk_widget_has_css_class(GTK_WIDGET(root), "omni-translucent")) return;
  omni_request_window_blur(GTK_WINDOW(root), enabled);
  if (enabled)
    gtk_widget_add_css_class(GTK_WIDGET(root), "omni-translucent");
  else
    gtk_widget_remove_css_class(GTK_WIDGET(root), "omni-translucent");
}
