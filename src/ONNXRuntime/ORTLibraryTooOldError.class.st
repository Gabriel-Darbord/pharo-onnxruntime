"
I am signaled when the library is older than the version of the C API that this binding asks for, which is ORTApiDeclarations class>>#apiVersion.

Example, with the library of the release 1.23:

	ORTLibrary path: '/path/to/libonnxruntime.1.23.2.dylib'.
	ORTRuntime current ""signals me""
"
Class {
	#name : 'ORTLibraryTooOldError',
	#superclass : 'ORTLibraryError',
	#category : 'ONNXRuntime-Errors',
	#package : 'ONNXRuntime',
	#tag : 'Errors'
}
