// Adapted from SOL Node Android saayn_s4_optimized.c. See Android-LICENSE.
#include "Sol.h"
#include <Accelerate/Accelerate.h>
#include <math.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <fcntl.h>
#include <unistd.h>
#include <stdlib.h>
#include <string.h>
#include <float.h>
#define D 768
#define NUM_HEADS 12
#define HEAD_DIM 64
#define MAX_CONTEXT SOL_CONTEXT
#define VOCAB 50257
#define L 12
#define BLOCK (12*D*D + 13*D)
#define BYTES (sizeof(float)*((VOCAB+1024+2)*D + L*BLOCK + 4*D*D))
struct SolModel {
    const float *data;
    float *scratch;
    int length;
    int tuned;
};
SolModel *sol_open(const char *path) {
    int fd = open(path, O_RDONLY);
    struct stat st;
    if (fd < 0) return NULL;
    if (fstat(fd, &st) || st.st_size != BYTES) { close(fd); return NULL; }
    void *ptr=mmap(NULL,BYTES,PROT_READ,MAP_PRIVATE,fd,0);
    close(fd);
    if (ptr==MAP_FAILED) return NULL;
    SolModel *m=calloc(1,sizeof(*m));
    if (m) m->scratch=calloc((3*L+8)*MAX_CONTEXT*D+VOCAB,sizeof(float));
    if (!m || !m->scratch) { free(m); munmap(ptr,BYTES); return NULL; }
    m->data=ptr;
    return m;
}
void sol_close(SolModel *m) {
    if(m) { munmap((void*)m->data,BYTES); free(m->scratch); free(m); }
}
void sol_add_embedding(SolModel *m, int id, float *out) {
    if (id>=0 && id<VOCAB) vDSP_vadd(out,1,m->data+id*D,1,out,1,D);
}
static void layer_norm(
    const float *input,
    int rows,
    int cols,
    const float *gain,
    const float *bias,
    float *output
) {
    for (int row = 0; row < rows; ++row) {
        const float *src = input + (size_t)row * cols;
        float *dst = output + (size_t)row * cols;
        double sum = 0.0;
        for (int col = 0; col < cols; ++col) sum += src[col];
        float mean = (float)(sum / cols);
        double variance_sum = 0.0;
        for (int col = 0; col < cols; ++col) {
            double delta = (double)src[col] - mean;
            variance_sum += delta * delta;
        }
        float inverse_std = 1.0f / sqrtf((float)(variance_sum / cols) + 1e-5f);
        for (int col = 0; col < cols; ++col) {
            dst[col] = (src[col] - mean) * inverse_std * gain[col] + bias[col];
        }
    }
}

static void gelu_in_place(float *values, size_t count) {
    const float factor = sqrtf(2.0f / 3.14159265358979323846f);
    for (size_t i = 0; i < count; ++i) {
        const float x = values[i];
        values[i] = 0.5f * x * (1.0f + tanhf(factor * (x + 0.044715f * x * x * x)));
    }
}


static void linear(const float *x,int n,int in,int out,const float *w,const float *b,float *y){
    for(int i=0;i<n;i++) memcpy(y+i*out,b,out*sizeof(float));
    cblas_sgemm(CblasRowMajor,CblasNoTrans,CblasNoTrans,n,out,in,1,x,in,w,out,1,y,out);
}
// A single model belongs to one serial executor. A zero offset starts a new request.
static int32_t forward(SolModel *m,const int32_t *ids,int n,int offset,int tuned,const float *route) {
    if(!m || !ids || n<=0 || offset<0 || offset>=MAX_CONTEXT || n>MAX_CONTEXT-offset ||
       (offset && (offset!=m->length || tuned!=m->tuned))) return -1;
    for(int i=0;i<n;i++) if(ids[i]<0 || ids[i]>=VOCAB) return -1;
    const float *w=m->data,*pos=w+VOCAB*D,*final=pos+1024*D;
    float *x=m->scratch+L*MAX_CONTEXT*3*D,*y=x+n*D,*a=y+n*D,*proj=a+n*D,*mlp=proj+n*D;
    for(int i=0;i<n;i++) vDSP_vadd(w+ids[i]*D,1,pos+(offset+i)*D,1,x+i*D,1,D);
    for(int l=0;l<L;l++){
        const float *p=final+2*D+l*BLOCK;
        layer_norm(x,n,D,p,p+D,y); p+=2*D;
        float *qkv=m->scratch+l*MAX_CONTEXT*3*D;
        linear(y,n,D,3*D,p,p+3*D*D,qkv+offset*3*D); p+=3*D*D+3*D;
        for(int i=0;i<n;i++) for(int h=0;h<NUM_HEADS;h++){
            int count=offset+i+1;
            float scores[MAX_CONTEXT],high=-FLT_MAX,total=0;
            float *base=qkv+h*HEAD_DIM,*q=base+(count-1)*3*D;
            cblas_sgemv(CblasRowMajor,CblasNoTrans,count,HEAD_DIM,0.125f,base+D,3*D,q,1,0,scores,1);
            for(int j=0;j<count;j++) high=fmaxf(high,scores[j]);
            for(int j=0;j<count;j++){scores[j]=expf(scores[j]-high); total+=scores[j];}
            cblas_sgemv(CblasRowMajor,CblasTrans,count,HEAD_DIM,1/total,base+2*D,3*D,scores,1,0,a+i*D+h*HEAD_DIM,1);
        }
        linear(a,n,D,D,p,p+D*D,proj); p+=D*D+D;
        vDSP_vadd(x,1,proj,1,x,1,n*D);
        layer_norm(x,n,D,p,p+D,y); p+=2*D;
        linear(y,n,D,4*D,p,p+4*D*D,mlp); p+=4*D*D+4*D;
        gelu_in_place(mlp,n*4*D);
        const float *project=p;
        if(l==L-1 && (route || tuned)) project=route?route:final+2*D+L*BLOCK;
        linear(mlp,n,4*D,D,project,p+4*D*D,proj);
        vDSP_vadd(x,1,proj,1,x,1,n*D);
    }
    layer_norm(x+(n-1)*D,1,D,final,final+D,y);
    if (route) {
        // Restricted tied output rows from Tools/train_sequences.py.
        const int labels[]={7, 8, 28, 66, 320, 961, 1177, 1220, 1326, 2093, 2364, 2502, 3419, 3742, 5109, 5458, 5691, 10236, 12114, 12947, 17440, 23569, 27530, 43616, 50256};
        float best=-FLT_MAX;
        int result=-1;
        for(size_t i=0;i<sizeof(labels)/sizeof(labels[0]);i++){
            float score=cblas_sdot(D,w+labels[i]*D,1,y,1);
            if(score>best){best=score;result=labels[i];}
        }
        m->length=n+offset; m->tuned=tuned;
        return isfinite(best) ? result : -1;
    }
    float *logits=mlp+4*n*D;
    cblas_sgemv(CblasRowMajor,CblasNoTrans,VOCAB,D,1,w,D,y,1,0,logits,1);
    vDSP_Length best; float score;
    vDSP_maxvi(logits,1,&score,&best,VOCAB);
    m->length=n+offset; m->tuned=tuned;
    return isfinite(score) ? (int32_t)best : -1;
}

int32_t sol_step(SolModel *m,const int32_t *ids,int n,int offset,int tuned) {
    return forward(m,ids,n,offset,tuned,NULL);
}
int32_t sol_function(SolModel *m,const int32_t *ids,int n,int offset,const float *projection) {
    return projection ? forward(m,ids,n,offset,2,projection) : -1;
}
