"
I say what a model declares for one input or output: its name, its type and its shape.

A dimension of my shape is an integer when the model fixes it, a string when the model only gives it a name, and nil when it says nothing. My shape is nil when the model declares none.

Example:

	info := session inputs first.
	info name.              ""'images'""
	info type.              ""#float""
	info shape.             ""#('batch' 3 224 224)""
	info typeDescription.   ""'tensor(float)'""

This binding runs models with dense tensors. The other types have a description, such as 'seq(tensor(float))', and asking for their element type signals an ORTUnsupportedTypeError.

Instance variables:
- name: the name of the input or of the output
- typeDescription: the type as ONNX Runtime writes it
- code: the number of the element type in the C API, or nil when I am no dense tensor
- shape: an array, or nil
"
Class {
	#name : 'ORTValueInfo',
	#superclass : 'Object',
	#instVars : [
		'name',
		'typeDescription',
		'code',
		'shape'
	],
	#category : 'ONNXRuntime-Sessions',
	#package : 'ONNXRuntime',
	#tag : 'Sessions'
}

{ #category : 'testing' }
ORTValueInfo >> accepts: aShape [
	"Whether a tensor of this shape has the declared number of dimensions, with the declared sizes."

	shape ifNil: [ ^ true ].
	shape size = aShape size ifFalse: [ ^ false ].
	^ (shape with: aShape collect: [ :declared :given | declared isInteger not or: [ declared = given ] ]) allSatisfy: [ :each |
		  each ]
]

{ #category : 'accessing' }
ORTValueInfo >> elementType [

	self isTensor ifFalse: [
			ORTUnsupportedTypeError signal: ('{1} has the type {2}. Only dense tensors are supported.' format: {
						 name.
						 typeDescription }) ].
	^ ORTElementType code: code
]

{ #category : 'testing' }
ORTValueInfo >> isTensor [
	"Whether I am a dense tensor."

	^ code isNotNil
]

{ #category : 'accessing' }
ORTValueInfo >> name [

	^ name
]

{ #category : 'initialization' }
ORTValueInfo >> name: aString typeDescription: aDescription code: anInteger shape: aShape [

	name := aString.
	typeDescription := aDescription.
	code := anInteger.
	shape := aShape
]

{ #category : 'printing' }
ORTValueInfo >> printOn: aStream [

	super printOn: aStream.
	aStream
		nextPut: $(;
		print: name;
		space;
		print: typeDescription;
		space;
		print: shape;
		nextPut: $)
]

{ #category : 'accessing' }
ORTValueInfo >> shape [

	^ shape
]

{ #category : 'accessing' }
ORTValueInfo >> type [
	"The name of the element type, such as #float."

	^ self elementType name
]

{ #category : 'accessing' }
ORTValueInfo >> typeDescription [

	^ typeDescription
]
