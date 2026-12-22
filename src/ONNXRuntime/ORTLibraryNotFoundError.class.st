"
I am signaled when there is no library at the path given, or at none of the places where ORTLibrary looks for it. My message lists these places.

Example:

	ORTLibrary path: '/no/such/libonnxruntime.so'.
	ORTRuntime current ""signals me""
"
Class {
	#name : 'ORTLibraryNotFoundError',
	#superclass : 'ORTLibraryError',
	#category : 'ONNXRuntime-Errors',
	#package : 'ONNXRuntime',
	#tag : 'Errors'
}
