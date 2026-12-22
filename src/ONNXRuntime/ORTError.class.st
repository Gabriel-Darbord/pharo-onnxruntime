"
I am the superclass of every error of this binding. Handle me to handle them all.

Example:

	[ ORTSession onFile: 'no such file.onnx' ]
		on: ORTError
		do: [ :error | error messageText ]
"
Class {
	#name : 'ORTError',
	#superclass : 'Error',
	#category : 'ONNXRuntime-Errors',
	#package : 'ONNXRuntime',
	#tag : 'Errors'
}
