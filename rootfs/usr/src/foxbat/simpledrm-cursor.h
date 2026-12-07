/* SPDX-License-Identifier: GPL-2.0-only
 *
 * A mouse cursor for screens set up by the firmware, which have no cursor of their own. Chrome never draws one itself.
 * Included by simpledrm.c when build-kernel-mac.sh builds Foxbat's kernel.
 *
 * What the cursor covers is kept in "under". A picture that Chrome draws there first has the cursor taken away, then put back. */
#include <linux/mutex.h>
#include <drm/drm_gem.h>

#define FOXBAT_CURSOR_MAX 128

static struct {
	struct mutex lock;
	u32 image[FOXBAT_CURSOR_MAX * FOXBAT_CURSOR_MAX], under[FOXBAT_CURSOR_MAX * FOXBAT_CURSOR_MAX];
	int x, y, w, h;			/* where it should be; w is 0 without a cursor */
	struct drm_rect on;		/* where it's drawn */
	bool drawn, enabled;
} foxbat_cursor = { .lock = __MUTEX_INITIALIZER(foxbat_cursor.lock) };

static void foxbat_cursor_erase(struct drm_sysfb_device *sysfb)
{
	struct drm_rect *r = &foxbat_cursor.on;
	int y, w = drm_rect_width(r);

	if (!foxbat_cursor.drawn)
		return;
	foxbat_cursor.drawn = false;
	for (y = r->y1; y < r->y2; y++)
		iosys_map_memcpy_to(&sysfb->fb_addr, y * sysfb->fb_pitch + r->x1 * 4,
				    &foxbat_cursor.under[(y - r->y1) * w], w * 4);
}

static u32 foxbat_cursor_blend(u32 under, u32 over, bool ten)
{
	u32 a = over >> 24, out = 0;
	int i;

	if (!a)
		return under;
	for (i = 0; i < 3; i++) {
		u32 o = (over >> (8 * i)) & 0xff;

		if (ten) {
			u32 u = (under >> (10 * i)) & 0x3ff;

			out |= min_t(u32, o * 1023 / 255 + u * (255 - a) / 255, 1023) << (10 * i);
		} else {
			u32 u = (under >> (8 * i)) & 0xff;

			out |= min_t(u32, o + u * (255 - a) / 255, 255) << (8 * i);
		}
	}
	return out | (under & (ten ? 0xc0000000 : 0xff000000));
}

static void foxbat_cursor_draw(struct drm_sysfb_device *sysfb)
{
	static u32 row[FOXBAT_CURSOR_MAX];
	u32 format = sysfb->fb_format->format;
	bool ten = format == DRM_FORMAT_XRGB2101010 || format == DRM_FORMAT_ARGB2101010;
	struct drm_rect r, screen;
	int x, y, w;

	if (!foxbat_cursor.enabled || !foxbat_cursor.w || (!ten && format != DRM_FORMAT_XRGB8888 && format != DRM_FORMAT_ARGB8888))
		return;
	drm_rect_init(&r, foxbat_cursor.x, foxbat_cursor.y, foxbat_cursor.w, foxbat_cursor.h);
	drm_rect_init(&screen, 0, 0, sysfb->fb_mode.hdisplay, sysfb->fb_mode.vdisplay);
	if (!drm_rect_intersect(&r, &screen))
		return;
	w = drm_rect_width(&r);
	for (y = r.y1; y < r.y2; y++) {
		u32 *under = &foxbat_cursor.under[(y - r.y1) * w];
		u32 *image = &foxbat_cursor.image[(y - foxbat_cursor.y) * foxbat_cursor.w + r.x1 - foxbat_cursor.x];
		size_t at = y * sysfb->fb_pitch + r.x1 * 4;

		iosys_map_memcpy_from(under, &sysfb->fb_addr, at, w * 4);
		for (x = 0; x < w; x++)
			row[x] = foxbat_cursor_blend(under[x], image[x], ten);
		iosys_map_memcpy_to(&sysfb->fb_addr, at, row, w * 4);
	}
	foxbat_cursor.on = r;
	foxbat_cursor.drawn = true;
}

static int foxbat_cursor_set(struct drm_crtc *crtc, struct drm_file *file, u32 handle, u32 w, u32 h)
{
	struct drm_sysfb_device *sysfb = to_drm_sysfb_device(crtc->dev);
	struct drm_gem_object *obj = NULL;
	struct iosys_map map;
	int ret, idx;

	if (handle) {
		if (!w || !h || w > FOXBAT_CURSOR_MAX || h > FOXBAT_CURSOR_MAX)
			return -EINVAL;
		obj = drm_gem_object_lookup(file, handle);
		if (!obj)
			return -ENOENT;
		ret = obj->size < w * h * 4 ? -EINVAL : drm_gem_vmap(obj, &map);
		if (ret) {
			drm_gem_object_put(obj);
			return ret;
		}
	}
	mutex_lock(&foxbat_cursor.lock);
	if (drm_dev_enter(crtc->dev, &idx)) {
		foxbat_cursor_erase(sysfb);
		foxbat_cursor.w = handle ? w : 0;
		foxbat_cursor.h = handle ? h : 0;
		if (handle)
			iosys_map_memcpy_from(foxbat_cursor.image, &map, 0, w * h * 4);
		foxbat_cursor_draw(sysfb);
		drm_dev_exit(idx);
	}
	mutex_unlock(&foxbat_cursor.lock);
	if (obj) {
		drm_gem_vunmap(obj, &map);
		drm_gem_object_put(obj);
	}
	return 0;
}

static int foxbat_cursor_move(struct drm_crtc *crtc, int x, int y)
{
	struct drm_sysfb_device *sysfb = to_drm_sysfb_device(crtc->dev);
	int idx;

	mutex_lock(&foxbat_cursor.lock);
	if (drm_dev_enter(crtc->dev, &idx)) {
		foxbat_cursor_erase(sysfb);
		foxbat_cursor.x = clamp(x, -32768, 32767);
		foxbat_cursor.y = clamp(y, -32768, 32767);
		foxbat_cursor_draw(sysfb);
		drm_dev_exit(idx);
	}
	mutex_unlock(&foxbat_cursor.lock);
	return 0;
}

static void foxbat_plane_update(struct drm_plane *plane, struct drm_atomic_commit *state)
{
	struct drm_sysfb_device *sysfb = to_drm_sysfb_device(plane->dev);
	struct drm_rect damage, on;
	bool touched;
	int idx;

	mutex_lock(&foxbat_cursor.lock);
	on = foxbat_cursor.on;
	touched = !foxbat_cursor.drawn || (drm_atomic_helper_damage_merged(drm_atomic_get_old_plane_state(state, plane),
					   drm_atomic_get_new_plane_state(state, plane), &damage) && drm_rect_intersect(&on, &damage));
	foxbat_cursor.enabled = true;
	if (touched && drm_dev_enter(plane->dev, &idx)) {
		foxbat_cursor_erase(sysfb);
		drm_dev_exit(idx);
	}
	drm_sysfb_plane_helper_atomic_update(plane, state);
	if (touched && drm_dev_enter(plane->dev, &idx)) {
		foxbat_cursor_draw(sysfb);
		drm_dev_exit(idx);
	}
	mutex_unlock(&foxbat_cursor.lock);
}

static void foxbat_plane_disable(struct drm_plane *plane, struct drm_atomic_commit *state)
{
	mutex_lock(&foxbat_cursor.lock);
	foxbat_cursor.enabled = foxbat_cursor.drawn = false;
	drm_sysfb_plane_helper_atomic_disable(plane, state);
	mutex_unlock(&foxbat_cursor.lock);
}
