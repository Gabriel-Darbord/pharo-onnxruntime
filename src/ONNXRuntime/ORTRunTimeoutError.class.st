"
I am signaled when somebody waited for an ORTRun or an ORTOpening as long as they wanted. The work itself goes on: wait again, or cancel it.

Example:

	run := session evaluateAsync: { 'x' -> #( 1 2 ) }.
	[ run waitAtMost: 1 second ]
		on: ORTRunTimeoutError
		do: [ :error | run cancel ]
"
Class {
	#name : 'ORTRunTimeoutError',
	#superclass : 'ORTError',
	#category : 'ONNXRuntime-Errors',
	#package : 'ONNXRuntime',
	#tag : 'Errors'
}
