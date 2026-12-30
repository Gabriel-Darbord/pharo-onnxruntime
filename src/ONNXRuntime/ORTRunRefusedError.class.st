"
I am signaled when an ORTRunQueue takes no more work: it has as many runs as it may have, or the image is about to be saved or to quit. The openings of models have no limit, so only the second one refuses them. Nothing was started, and nothing is left to release. My message says which one it is.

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
