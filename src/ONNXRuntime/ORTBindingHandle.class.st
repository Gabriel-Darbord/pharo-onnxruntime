"
I release an OrtIoBinding before dropping the hold on the OrtSession that owns it. This order also applies to finalization.

Example:

	ORTBindingHandle new createFor: binding session: sessionHandle
"
Class {
	#name : 'ORTBindingHandle',
	#superclass : 'ORTHandle',
	#instVars : [
		'parent'
	],
	#category : 'ONNXRuntime-Native',
	#package : 'ONNXRuntime',
	#tag : 'Native'
}

{ #category : 'initialization' }
ORTBindingHandle >> createFor: owner session: aHandle [

	| library sessionAddress |
	library := aHandle runtime.
	library complete: [
			library critical: [
					sessionAddress := aHandle hold.
					[
						parent := aHandle.
						self
							runtime: library
							address: (library addressFrom: [ :out |
										 library call: 'CreateIoBinding' with: {
												 sessionAddress.
												 out } ])
							releaser: 'ReleaseIoBinding'
							description: 'binding' ] ifCurtailed: [ aHandle letGo ].
					self releaseAfter: owner ] ]
]

{ #category : 'testing' }
ORTBindingHandle >> isSessionOpen [

	^ parent isOpen
]

{ #category : 'private' }
ORTBindingHandle >> releaseNative: released [

	[ super releaseNative: released ] ensure: [ parent letGo ]
]

{ #category : 'private' }
ORTBindingHandle >> sessionAddress [

	^ parent address
]
