"
I say how much memory the process of the VM has, as the operating system sees it: the memory of ONNX Runtime is not in the image, so the VM cannot count it.

Example:

	ORTProcessMemory new residentBytes
"
Class {
	#name : 'ORTProcessMemory',
	#superclass : 'Object',
	#category : 'ONNXRuntime-Tests-Support',
	#package : 'ONNXRuntime-Tests',
	#tag : 'Support'
}

{ #category : 'accessing' }
ORTProcessMemory >> pageSize [

	^ (LibC resultOfCommand: 'getconf PAGESIZE') trimBoth asInteger
]

{ #category : 'accessing' }
ORTProcessMemory >> residentBytes [
	"Linux says it in a file, macOS through the command ps."

	| file |
	file := '/proc/self/statm' asFileReference.
	^ file exists
		  ifTrue: [ (file readStreamDo: [ :stream | (stream upToEnd substrings at: 2) asInteger ]) * self pageSize ]
		  ifFalse: [ (LibC resultOfCommand: 'ps -o rss= -p $PPID') trimBoth asInteger * 1024 ]
]
