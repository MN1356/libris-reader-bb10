#ifndef LIBRIS_OCR_API_H
#define LIBRIS_OCR_API_H

#ifdef __cplusplus
extern "C" {
#endif

typedef struct LibrisOcrWord {
    float x0;
    float y0;
    float x1;
    float y1;
    int line_id;
    int block_id;
    int offset;
    int length;
} LibrisOcrWord;

int libris_ocr_init(const char *tessdata_dir, const char *lang);
int libris_ocr_recognize_rgbx(
    const unsigned char *rgbx,
    int width,
    int height,
    int stride,
    LibrisOcrWord **out_words,
    int *out_count,
    char **out_utf8,
    int *out_utf8_len);
void libris_ocr_free_result(LibrisOcrWord *words, char *utf8_buf);
void libris_ocr_shutdown(void);

#ifdef __cplusplus
}
#endif

#endif /* LIBRIS_OCR_API_H */
