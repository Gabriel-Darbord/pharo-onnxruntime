"
I say what a model declares for one input or output: its name and its type. The type of a tensor has a shape too.

A dimension of my shape is an integer when the model fixes it, a string when the model only gives it a name, and nil when it says nothing. My shape is nil when the model declares none.

Example:

	info := session inputs first.
	info name.              ""'images'""
	info type.              ""#float""
	info shape.             ""#('batch' 3 224 224)""
	info typeDescription.   ""'tensor(float)'""

A sequence, a map or an optional value has no element type of its own. My value type says what is inside:

	info := session outputs last.
	info typeDescription.             ""'seq(map(string,tensor(float)))'""
	info valueType itemType keyType.  ""#string""

Instance variables:
- name: the name of the input or of the output
- valueType: an ORTValueType
"
Class {
	#name : 'ORTValueInfo',
	#superclass : 'Object',
	#instVars : [
		'name',
		'valueType'
	],
	#category : 'ONNXRuntime-Sessions',
	#package : 'ONNXRuntime',
	#tag : 'Sessions'
}

{ #category : 'accessing' }
ORTValueInfo >> elementType [
	"The ORTElementType of the tensor that I declare. The other types have none: see #valueType."

	(self isTensor or: [ self isSparseTensor ]) ifFalse: [
			ORTUnsupportedTypeError signal: ('{1} has the type {2}, which is no tensor: ask for its valueType.' format: {
						 name.
						 self typeDescription }) ].
	^ valueType elementType
]

{ #category : 'testing' }
ORTValueInfo >> isOptional [
	"Whether a value may be absent."

	^ valueType isOptional
]

{ #category : 'testing' }
ORTValueInfo >> isSparseTensor [

	^ valueType isSparseTensor
]

{ #category : 'testing' }
ORTValueInfo >> isTensor [
	"Whether I am a dense tensor."

	^ valueType isTensor
]

{ #category : 'accessing' }
ORTValueInfo >> name [

	^ name
]

{ #category : 'initialization' }
ORTValueInfo >> name: aString valueType: aValueType [

	name := aString.
	valueType := aValueType
]

{ #category : 'printing' }
ORTValueInfo >> printOn: aStream [

	super printOn: aStream.
	aStream
		nextPut: $(;
		print: name;
		space;
		print: self typeDescription;
		space;
		print: self shape;
		nextPut: $)
]

{ #category : 'accessing' }
ORTValueInfo >> shape [
	"The shape of the tensor that I declare."

	^ valueType shape
]

{ #category : 'accessing' }
ORTValueInfo >> type [
	"The name of the element type, such as #float."

	^ self elementType name
]

{ #category : 'accessing' }
ORTValueInfo >> typeDescription [
	"The type as ONNX Runtime writes it."

	^ valueType description
]

{ #category : 'accessing' }
ORTValueInfo >> valueType [
	"The type that the model declares, with the types that it holds."

	^ valueType
]
