"
I am signaled when a sequence should be made of nothing. The C API of ONNX Runtime makes a sequence from the values that it holds, and refuses to make one without a value. It reads an empty sequence, and gives it to a model, like any other.

A model can make an empty sequence of tensors. ORTSequence class>>#emptyOf: does it:

	sequence := ORTSequence emptyOf: #float.
	session run: { 'tensors' -> sequence }.
	sequence close
"
Class {
	#name : 'ORTEmptySequenceError',
	#superclass : 'ORTInvalidValueError',
	#category : 'ONNXRuntime-Errors',
	#package : 'ONNXRuntime',
	#tag : 'Errors'
}

{ #category : 'signalling' }
ORTEmptySequenceError class >> signalFor: aSequenceType [
	"Say what makes an empty sequence of this type, when something does."

	^ self signal: (String streamContents: [ :stream |
				   stream nextPutAll: ('The C API of ONNX Runtime cannot make an empty {1}.' format: { aSequenceType description }).
				   aSequenceType itemType isTensor ifTrue: [
						   stream nextPutAll:
							   (' A small model can: give ORTSequence emptyOf: {1} to #run:.' format:
								    { aSequenceType itemType elementType name printString }) ] ])
]
