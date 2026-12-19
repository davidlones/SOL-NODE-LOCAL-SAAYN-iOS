#ifndef SOL_H
#define SOL_H
#define SOL_CONTEXT 512
#include <stdint.h>
typedef struct SolModel SolModel;
SolModel *sol_open(const char *path);
void sol_close(SolModel *model);
int32_t sol_step(SolModel *model, const int32_t *ids, int32_t n, int32_t offset, int32_t tuned);
void sol_add_embedding(SolModel *model, int32_t id, float *out);
int32_t sol_function(SolModel *model, const int32_t *ids, int32_t n, int32_t offset, const float *projection);
#endif
