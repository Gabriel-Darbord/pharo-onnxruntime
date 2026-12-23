"
I am signaled when an ORTRunQueue takes no more runs: it is full, or the image is about to be saved or to quit. Nothing was started, and nothing is left to release. My message says which one it is.

Example:

	[ session evaluateAsync: { 'x' -> #( 1 2 ) } ]
		on: ORTRunRefusedError
		do: [ :error | 'Try again later' ]
"
Class {
	#name : 'ORTRunRefusedError',
	#superclass : 'ORTError',
	#category : 'ONNXRuntime-Errors',
	#package : 'ONNXRuntime',
	#tag : 'Errors'
}
