"
I check what is read in the first bytes of a native library, for each format.
"
Class {
	#name : 'ORTBinaryFormatTest',
	#superclass : 'TestCase',
	#category : 'ONNXRuntime-Tests-Native',
	#package : 'ONNXRuntime-Tests',
	#tag : 'Native'
}

{ #category : 'examples' }
ORTBinaryFormatTest class >> elfHeaderFor: aProcessor [

	| header |
	header := ByteArray new: 64.
	header replaceFrom: 1 to: 4 with: #[ 16r7F 16r45 16r4C 16r46 ].
	header at: 19 put: aProcessor \\ 256.
	header at: 20 put: aProcessor // 256.
	^ header
]

{ #category : 'private' }
ORTBinaryFormatTest >> targetsOf: bytes [

	^ (ORTBinaryFormat on: bytes) targets
]

{ #category : 'tests' }
ORTBinaryFormatTest >> testElf [

	self assert: (self targetsOf: (self class elfHeaderFor: 62)) equals: #( 'Linux x64' ).
	self assert: (self targetsOf: (self class elfHeaderFor: 183)) equals: #( 'Linux arm64' ).
	self assert: (self targetsOf: (self class elfHeaderFor: 40)) equals: #( 'Linux processor 40' )
]

{ #category : 'tests' }
ORTBinaryFormatTest >> testMachO [

	self assert: (self targetsOf: #[ 16rCF 16rFA 16rED 16rFE 7 0 0 1 0 0 0 0 ]) equals: #( 'macOS x64' ).
	self assert: (self targetsOf: #[ 16rCF 16rFA 16rED 16rFE 12 0 0 1 0 0 0 0 ]) equals: #( 'macOS arm64' )
]

{ #category : 'tests' }
ORTBinaryFormatTest >> testMachOForSeveralProcessors [

	self
		assert:
		(self targetsOf: #[ 16rCA 16rFE 16rBA 16rBE 0 0 0 2 ] , #[ 1 0 0 7 ] , (ByteArray new: 16) , #[ 1 0 0 12 ] , (ByteArray new: 16))
		equals: #( 'macOS x64' 'macOS arm64' )
]

{ #category : 'tests' }
ORTBinaryFormatTest >> testOtherFiles [

	{
		#[  ].
		#[ 1 2 3 ].
		'MZ' asByteArray.
		'#!/bin/sh' asByteArray.
		#[ 16r7F 16r45 16r4C 16r46 ].
		#[ 16rCA 16rFE 16rBA 16rBE 0 0 0 2 ] } do: [ :bytes | self assertEmpty: (self targetsOf: bytes) ]
]

{ #category : 'tests' }
ORTBinaryFormatTest >> testTheVMRunsOnThisTarget [
	"What is asked of a library is what the program that runs this test is made of."

	self
		assertCollection: (ORTBinaryFormat readFile: Smalltalk vm fullPath asFileReference) targets
		includesAll: { ORTBinaryFormat thisTarget }
]

{ #category : 'tests' }
ORTBinaryFormatTest >> testWindows [

	| header |
	header := ByteArray new: 256.
	header replaceFrom: 1 to: 2 with: 'MZ' asByteArray.
	header at: 61 put: 128.
	header replaceFrom: 129 to: 132 with: #[ 16r50 16r45 0 0 ].
	header replaceFrom: 133 to: 134 with: #[ 16r64 16r86 ].
	self assert: (self targetsOf: header) equals: #( 'Windows x64' ).
	header replaceFrom: 133 to: 134 with: #[ 16r64 16rAA ].
	self assert: (self targetsOf: header) equals: #( 'Windows arm64' )
]
