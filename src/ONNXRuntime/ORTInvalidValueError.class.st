"
I am signaled when a value cannot be given to ONNX Runtime, or cannot be made from what was given: a tensor where the model needs a sequence, a map with a key of another type, a missing input. My message says where the wrong part is.

Example, with a model that takes a sequence of tensors:

	session evaluate: { 'tensors' -> { #( 1 2 ). #( 'three' ) } } ""input tensors[2]: 'three' does not fit in the element type float""
"
Class {
	#name : 'ORTInvalidValueError',
	#superclass : 'ORTError',
	#category : 'ONNXRuntime-Errors',
	#package : 'ONNXRuntime',
	#tag : 'Errors'
}
