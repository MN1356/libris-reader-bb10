#ifndef LIBRIS_MUPDF_TEXT_API_H
#define LIBRIS_MUPDF_TEXT_API_H

#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
    float x0;
    float y0;
    float x1;
    float y1;
    int line_id;
    int block_id;
    int offset;
    int length;
} LibrisPdfWordBox;

int libris_mupdf_extract_page_words(
    const char *file_path,
    const char *password,
    int page_num_1based,
    LibrisPdfWordBox **out_words,
    int *out_count,
    char **out_utf8,
    int *out_utf8_len
);

void libris_mupdf_free_words(LibrisPdfWordBox *words, char *utf8_buf);
void libris_mupdf_close_cache(void);

int libris_mupdf_render_page(
    const char *file_path,
    const char *password,
    int page_num_1based,
    int target_width,
    int rotation_deg,
    int invert,
    int auto_crop,
    unsigned char **out_rgbx,
    int *out_width,
    int *out_height
);

void libris_mupdf_free_bitmap(unsigned char *buf);

typedef struct {
    float x0;
    float y0;
    float x1;
    float y1;
} LibrisPdfImageRect;

int libris_mupdf_get_page_image_rects(
    const char *file_path,
    const char *password,
    int page_num_1based,
    LibrisPdfImageRect **out_rects,
    int *out_count
);

void libris_mupdf_free_image_rects(LibrisPdfImageRect *rects);

#ifdef __cplusplus
}
#endif

#endif
