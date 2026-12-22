"
I am signaled when a value is not a dense tensor: a sequence, a map, an optional value or a sparse tensor. My message names the type, as ONNX writes it: seq(tensor(float)).

Example, with a model whose output is a sequence:

	session run: { 'x' -> tensor } ""signals me, before the model runs""
"
Class {
	#name : 'ORTUnsupportedTypeError',
	#superclass : 'ORTError',
	#category : 'ONNXRuntime-Errors',
	#package : 'ONNXRuntime',
	#tag : 'Errors'
}
