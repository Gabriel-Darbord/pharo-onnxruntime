"
I am signaled when a tensor cannot be made from what was given: a shape that does not match the number of elements, or an element that its type cannot hold. No function of ONNX Runtime was called yet.

Example:

	ORTTensor fromArray: #( 300 ) shape: #( 1 ) type: #uint8 ""300 does not fit in uint8""
"
Class {
	#name : 'ORTInvalidTensorError',
	#superclass : 'ORTInvalidValueError',
	#category : 'ONNXRuntime-Errors',
	#package : 'ONNXRuntime',
	#tag : 'Errors'
}
