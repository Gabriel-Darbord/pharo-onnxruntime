"
I am signaled when a session or a tensor is used, or closed again, after it was closed, or after the image was started again: the memory it pointed to is gone.

Example:

	tensor := ORTTensor fromArray: #( 1 2 ) shape: #( 2 ) type: #int64.
	tensor close.
	tensor values ""signals me""
"
Class {
	#name : 'ORTClosedError',
	#superclass : 'ORTError',
	#category : 'ONNXRuntime-Errors',
	#package : 'ONNXRuntime',
	#tag : 'Errors'
}
