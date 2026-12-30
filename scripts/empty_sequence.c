/* The C API of ONNX Runtime 1.32.0 cannot make an empty sequence.

   CreateValue makes a sequence from its members. It refuses zero members,
   although an empty sequence is a value that ONNX allows, and that a model can
   answer. This program shows it without Pharo. INCLUDE is the directory of
   onnxruntime_c_api.h, and LIBRARY the file of the library:

       cc -I INCLUDE -o empty_sequence scripts/empty_sequence.c -ldl
       ./empty_sequence LIBRARY

   On Windows, in a command prompt of Visual Studio:

       cl /I INCLUDE scripts/empty_sequence.c
       empty_sequence LIBRARY

   It prints, for zero members then for one, the code of the answer and its
   message. The code 0 is a success. */

#ifdef _WIN32
#include <windows.h>
#define OPEN(file) ((void *)LoadLibraryA(file))
#define FIND(library, name) ((void *)GetProcAddress((HMODULE)(library), name))
#else
#include <dlfcn.h>
#define OPEN(file) dlopen(file, RTLD_NOW)
#define FIND(library, name) dlsym(library, name)
#endif
#include <stdio.h>
#include "onnxruntime_c_api.h"

static const OrtApi *api;

/* Prints the status, releases it, and answers whether it is a success. */
static int check(const char *what, OrtStatus *status) {
    printf("%s: %d %s\n", what, status ? (int)api->GetErrorCode(status) : 0,
           status ? api->GetErrorMessage(status) : "OK");
    if (!status) return 1;
    api->ReleaseStatus(status);
    return 0;
}

int main(int count, char **arguments) {
    void *library = count > 1 ? OPEN(arguments[1]) : NULL;
    const OrtApiBase *(*base)(void);
    const int64_t shape[] = {1};
    OrtAllocator *allocator;
    OrtValue *member = NULL, *sequence = NULL;
    OrtEnv *environment;

    if (!library || !(base = (const OrtApiBase *(*)(void))FIND(library, "OrtGetApiBase"))) {
        fprintf(stderr, "Give the file of the library ONNX Runtime\n");
        return 2;
    }
    api = base()->GetApi(ORT_API_VERSION);
    if (!api) return 2;
    if (!check("CreateEnv", api->CreateEnv(ORT_LOGGING_LEVEL_FATAL, "empty", &environment))
        || !check("DisableTelemetryEvents", api->DisableTelemetryEvents(environment))
        || !check("GetAllocatorWithDefaultOptions", api->GetAllocatorWithDefaultOptions(&allocator))
        || !check("CreateTensorAsOrtValue", api->CreateTensorAsOrtValue(
               allocator, shape, 1, ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT, &member)))
        return 2;

    if (check("CreateValue with 0 members", api->CreateValue(
            (const OrtValue *const *)&member, 0, ONNX_TYPE_SEQUENCE, &sequence)))
        api->ReleaseValue(sequence);
    if (check("CreateValue with 1 member", api->CreateValue(
            (const OrtValue *const *)&member, 1, ONNX_TYPE_SEQUENCE, &sequence)))
        api->ReleaseValue(sequence);

    api->ReleaseValue(member);
    api->ReleaseEnv(environment);
    return 0;
}
