"
I am a type that this binding can only name, such as a sparse tensor. A model that has me opens, and my outputs can be left out of a run. Every other use signals an ORTUnsupportedTypeError.

Example:

	(ORTOtherType named: 'sparse_tensor(float)') isSupported ""false""

Instance variables:
- description: the type as ONNX Runtime writes it
"
Class {
	#name : 'ORTOtherType',
	#superclass : 'ORTValueType',
	#instVars : [
		'description'
	],
	#category : 'ONNXRuntime-Types',
	#package : 'ONNXRuntime',
	#tag : 'Types'
}

{ #category : 'instance creation' }
ORTOtherType class >> named: aString [

	^ self new
		  description: aString;
		  yourself
]

{ #category : 'checking' }
ORTOtherType >> checkType: aValueType [

	self checkSupported
]

{ #category : 'accessing' }
ORTOtherType >> description [

	^ description
]

{ #category : 'initialization' }
ORTOtherType >> description: aString [

	description := aString
]

{ #category : 'testing' }
ORTOtherType >> isSupported [

	^ false
]

{ #category : 'converting' }
ORTOtherType >> readFrom: anAddress of: aRuntime [

	self checkSupported
]

{ #category : 'converting' }
ORTOtherType >> valueFrom: anObject in: aRuntime [

	self checkSupported
]

{ #category : 'converting' }
ORTOtherType >> valueOnAddress: anAddress of: aRuntime [

	self checkSupported
]
