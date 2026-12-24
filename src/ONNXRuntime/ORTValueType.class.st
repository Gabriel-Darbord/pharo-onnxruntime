"
I am the type of a value of ONNX Runtime: what a model declares for an input or an output, or what a value is. A type can hold another one: a sequence of maps from names to numbers is three types, one in the other.

My subclasses convert the values of their type. They make a native value from Pharo objects, read one, and check that a native value is what a model declares. My description is the type as ONNX Runtime writes it.

Example, with the model of a classifier:

	type := session outputs last valueType.
	type description.             ""'seq(map(string,tensor(float)))'""
	type isSequence.              ""true""
	type itemType keyType.        ""#string""
	type itemType itemType type.  ""#float""
"
Class {
	#name : 'ORTValueType',
	#superclass : 'Object',
	#category : 'ONNXRuntime-Types',
	#package : 'ONNXRuntime',
	#tag : 'Types'
}

{ #category : 'checking' }
ORTValueType >> check: anORTValue [
	"Signal an error when I am declared for this native value and it is not of my type. The library would not always find it: it may read memory that is not there."

	self checkType: anORTValue valueType
]

{ #category : 'checking' }
ORTValueType >> checkSupported [
	"Signal an error when a value of my type cannot be made or read."

	self isSupported ifFalse: [ ORTUnsupportedTypeError signal: ('The type {1} is not supported.' format: { self description }) ]
]

{ #category : 'checking' }
ORTValueType >> checkType: aValueType [
	"Signal an error when a value of that type is no value of mine."

	self subclassResponsibility
]

{ #category : 'accessing' }
ORTValueType >> description [
	"The type as ONNX Runtime writes it, such as seq(tensor(float))."

	self subclassResponsibility
]

{ #category : 'testing' }
ORTValueType >> isMap [

	^ false
]

{ #category : 'testing' }
ORTValueType >> isOptional [

	^ false
]

{ #category : 'testing' }
ORTValueType >> isSequence [

	^ false
]

{ #category : 'testing' }
ORTValueType >> isSparseTensor [

	^ false
]

{ #category : 'testing' }
ORTValueType >> isSupported [
	"Whether this binding makes and reads values of my type."

	self subclassResponsibility
]

{ #category : 'testing' }
ORTValueType >> isTensor [
	"Whether I am a dense tensor."

	^ false
]

{ #category : 'printing' }
ORTValueType >> printOn: aStream [

	super printOn: aStream.
	aStream
		nextPut: $(;
		nextPutAll: self description;
		nextPut: $)
]

{ #category : 'converting' }
ORTValueType >> readFrom: anAddress of: aRuntime [
	"The Pharo object for the native value at the address. It is a copy, and the native value stays the one of the caller."

	self subclassResponsibility
]

{ #category : 'private' }
ORTValueType >> refuse: aDescription [

	ORTInvalidValueError signal: ('It must be {1}, not {2}.' format: {
				 self description.
				 aDescription })
]

{ #category : 'accessing' }
ORTValueType >> shape [
	"Nil: only tensors have a shape."

	^ nil
]

{ #category : 'converting' }
ORTValueType >> valueFrom: anObject in: aRuntime [
	"A native value made of Pharo objects, in the memory of this runtime. The caller closes it."

	self subclassResponsibility
]

{ #category : 'converting' }
ORTValueType >> valueOn: aHandle [
	"The object that owns the native value of this handle, which is of my type."

	self subclassResponsibility
]

{ #category : 'converting' }
ORTValueType >> withoutShape [
	"The type that I share with values of other shapes."

	^ self
]
