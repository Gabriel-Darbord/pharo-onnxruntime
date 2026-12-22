"
I am the type of booleans. An element takes one byte. I take true and false only: 0 and 1 are errors.

Example:

	(ORTElementType named: #bool) encode: #( true false ). ""#[1 0]""
"
Class {
	#name : 'ORTBooleanType',
	#superclass : 'ORTBitsType',
	#category : 'ONNXRuntime-Tensors',
	#package : 'ONNXRuntime',
	#tag : 'Tensors'
}

{ #category : 'converting' }
ORTBooleanType >> bitsOf: aValue [

	aValue == true ifTrue: [ ^ 1 ].
	aValue == false ifTrue: [ ^ 0 ].
	self refuse: aValue
]

{ #category : 'converting' }
ORTBooleanType >> valueOf: anInteger [

	^ anInteger ~= 0
]

{ #category : 'private' }
ORTBooleanType >> valuesDescription [

	^ 'true and false'
]
