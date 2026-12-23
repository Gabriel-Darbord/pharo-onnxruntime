"
I am signaled when a value has a type that this binding cannot make or read, such as a sparse tensor. My message names the type, as ONNX writes it. I am also signaled when a value that is no tensor is asked for its element type.

Example, with a model whose input is a sparse tensor:

	session run: { 'x' -> tensor } ""signals me, before the model runs""
"
Class {
	#name : 'ORTUnsupportedTypeError',
	#superclass : 'ORTError',
	#category : 'ONNXRuntime-Errors',
	#package : 'ONNXRuntime',
	#tag : 'Errors'
}
