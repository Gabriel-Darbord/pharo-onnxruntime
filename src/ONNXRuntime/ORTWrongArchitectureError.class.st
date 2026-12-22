"
I am signaled when the library file was built for another system or another processor than the ones of this VM, or is no library at all. The file is not loaded.

Example, on macOS:

	ORTLibrary path: '/path/to/libonnxruntime.so'.
	ORTRuntime current ""signals me: it is a library for Linux""
"
Class {
	#name : 'ORTWrongArchitectureError',
	#superclass : 'ORTLibraryError',
	#category : 'ONNXRuntime-Errors',
	#package : 'ONNXRuntime',
	#tag : 'Errors'
}
