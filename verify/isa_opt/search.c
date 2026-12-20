#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
#include "t.h"
static int B; static int ord[256],no; static unsigned long long s0=88172645463325252ULL;
static inline unsigned long long R(){s0^=s0<<13;s0^=s0>>7;s0^=s0<<17;return s0;}
static double W[9]={0,0,.22,.40,.46,.5,1,2,4};
static int sup(int f,const int*c,int*mo){ /* minimal support */
 int on[NI],of[NI],a=0,b=0; for(int i=0;i<NI;i++){if(F[f][i]==1)on[a++]=c[i];else if(F[f][i]==0)of[b++]=c[i];}
 static int st[256],t=0;
 for(int k=0;k<no;k++){int m=ord[k];t++;for(int i=0;i<a;i++)st[on[i]&m]=t;int ok=1;for(int i=0;i<b;i++)if(st[of[i]&m]==t){ok=0;break;}if(ok){if(mo)*mo=m;return __builtin_popcount(m);}}
 return 8;}
static double cost(const int*c){double s=0;for(int f=0;f<NF;f++)s+=W[sup(f,c,0)];return s;}
int main(int ac,char**av){B=atoi(av[1]);s0^=atoll(av[2])*7919777;long N=atol(av[3]);int fix=ac>4;
 for(int k=0;k<=B;k++)for(int m=0;m<(1<<B);m++)if(__builtin_popcount(m)==k)ord[no++]=m;
 double best=1e9;int bc[NI];
 static const int old[NI]={0,1,2,4,5,6,7,16,17,18,19,20,21,22,23,24,32,33,34,35,36,48,49,50,51,52,53,54,55};
 if(fix){memcpy(bc,old,sizeof bc);best=cost(bc);} else
 for(int rs=0;rs<6;rs++){int c[NI],u[256];memset(u,0,sizeof u);c[0]=0;u[0]=1;for(int i=1;i<NI;i++){int v;do v=R()%(1<<B);while(u[v]);u[v]=1;c[i]=v;}
  double e=cost(c);for(long n=0;n<N;n++){double T=1.2*pow(.02/1.2,(double)n/N);int i=1+R()%(NI-1);int v=(R()&1)?R()%(1<<B):c[i]^(1<<(R()%B));if(v==c[i]||v==0)continue;int j=-1;if(u[v])for(int k=1;k<NI;k++)if(c[k]==v)j=k;int o=c[i];c[i]=v;if(j>0)c[j]=o;double g=cost(c);
   if(g<=e||exp((e-g)/T)*18446744073709551615.0>(double)R()){e=g;u[o]=j>0;u[v]=1;if(e<best-1e-9){best=e;memcpy(bc,c,sizeof c);}}else{c[i]=o;if(j>0)c[j]=v;}}}
 printf("cost %.2f\n",best);for(int i=0;i<NI;i++)printf("%s %d\n",IN[i],bc[i]);int h[9]={0};for(int f=0;f<NF;f++){int m;int k=sup(f,bc,&m);h[k]++;printf("# %s %d %x\n",FN[f],k,m);}printf("# hist");for(int k=0;k<9;k++)printf(" %d:%d",k,h[k]);puts("");}
