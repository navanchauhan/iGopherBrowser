#pragma once

static cairo_pattern_t *omni_crt_scanline_pattern(void) {
  static cairo_pattern_t *pattern = NULL;
  if (pattern) return pattern;
  cairo_surface_t *tile = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, 1, 3);
  cairo_t *tcr = cairo_create(tile);
  cairo_set_source_rgba(tcr, 0, 0, 0, 0.30);
  cairo_rectangle(tcr, 0, 0, 1, 1);
  cairo_fill(tcr);
  cairo_destroy(tcr);
  pattern = cairo_pattern_create_for_surface(tile);
  cairo_pattern_set_extend(pattern, CAIRO_EXTEND_REPEAT);
  cairo_pattern_set_filter(pattern, CAIRO_FILTER_NEAREST);
  cairo_surface_destroy(tile);
  return pattern;
}

// Keep the raster above the content without intercepting pointer or key events.
static void omni_crt_draw(GtkDrawingArea *area, cairo_t *cr, int width, int height, gpointer data) {
  int effects = GPOINTER_TO_INT(data);
  if (effects & 1) {
    cairo_set_source(cr, omni_crt_scanline_pattern());
    cairo_paint(cr);
  }
  if (effects & 2) {
    double x = width * 0.5, y = height * 0.5;
    cairo_pattern_t *shade = cairo_pattern_create_radial(x, y, MIN(width, height) * 0.3,
                                                        x, y, MAX(width, height) * 0.8);
    cairo_pattern_add_color_stop_rgba(shade, 0, 0, 0, 0, 0);
    cairo_pattern_add_color_stop_rgba(shade, 1.0/3, 0, 0, 0, 0);
    cairo_pattern_add_color_stop_rgba(shade, 2.0/3, 0, 0, 0, 0.30);
    cairo_pattern_add_color_stop_rgba(shade, 1, 0, 0, 0, 0.70);
    cairo_set_source(cr, shade);
    cairo_paint(cr);
    cairo_pattern_destroy(shade);
  }
}

OmniAdwNode *omni_adw_crt_new(OmniAdwNode *content, int32_t phosphor, int32_t scanlines, int32_t vignette) {
  if (!content) return NULL;
  if (phosphor) {
    gtk_widget_add_css_class(content->widget, "omni-terminal");
    gtk_widget_add_css_class(content->widget, phosphor == 2 ? "omni-amber" : "omni-green");
  }
  if (!scanlines && !vignette) return content;
  OmniAdwNode *overlay = omni_adw_overlay_new();
  omni_adw_node_append(overlay, content);
  GtkWidget *raster = gtk_drawing_area_new();
  gtk_widget_set_can_target(raster, FALSE);
  gtk_widget_set_focusable(raster, FALSE);
  gtk_widget_set_hexpand(raster, TRUE);
  gtk_widget_set_vexpand(raster, TRUE);
  gtk_drawing_area_set_draw_func(GTK_DRAWING_AREA(raster), omni_crt_draw,
                                GINT_TO_POINTER((scanlines ? 1 : 0) | (vignette ? 2 : 0)), NULL);
  gtk_overlay_add_overlay(GTK_OVERLAY(overlay->widget), raster);
  return overlay;
}
