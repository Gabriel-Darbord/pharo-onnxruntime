"
I am signaled when the library of ONNX Runtime cannot be used. My message says what to do. My subclasses tell the usual reasons apart: ORTLibraryNotFoundError, ORTWrongArchitectureError and ORTLibraryTooOldError.

Example:

	[ ORTRuntime current ]
		on: ORTLibraryError
		do: [ :error | error messageText ]
"
Class {
	#name : 'ORTLibraryError',
	#superclass : 'ORTError',
	#category : 'ONNXRuntime-Errors',
	#package : 'ONNXRuntime',
	#tag : 'Errors'
}
