import React, { useEffect, useRef } from 'react';
import * as THREE from 'three';

const Truck3DCanvas = () => {
  const mountRef = useRef(null);

  useEffect(() => {
    const container = mountRef.current;
    if (!container) return;

    const width = container.clientWidth || 600;
    const height = container.clientHeight || 460;

    // 1. Scene, Camera, Fog
    const scene = new THREE.Scene();
    scene.fog = new THREE.FogExp2(0x101827, 0.04);

    const camera = new THREE.PerspectiveCamera(42, width / height, 0.1, 100);
    camera.position.set(5.8, 3.4, 8.8);
    camera.lookAt(0, 0.9, 0);

    const renderer = new THREE.WebGLRenderer({ antialias: true, alpha: true });
    renderer.setSize(width, height);
    renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2));
    renderer.shadowMap.enabled = true;
    renderer.shadowMap.type = THREE.PCFShadowMap;
    container.appendChild(renderer.domElement);

    // 2. Realistic Lighting Setup
    const ambientLight = new THREE.AmbientLight(0xffffff, 0.85);
    scene.add(ambientLight);

    // Key Light (Cobalt Blue fill)
    const keyLight = new THREE.DirectionalLight(0x315EFB, 2.8);
    keyLight.position.set(7, 12, 6);
    keyLight.castShadow = true;
    scene.add(keyLight);

    // Rim / Edge Light (Teal reflection)
    const rimLight = new THREE.DirectionalLight(0x0F9D91, 2.2);
    rimLight.position.set(-8, 6, -5);
    scene.add(rimLight);

    // Warm undertone light
    const warmUnder = new THREE.DirectionalLight(0xF3A847, 0.6);
    warmUnder.position.set(0, -4, 4);
    scene.add(warmUnder);

    // 3. Materials
    const chromeMat = new THREE.MeshStandardMaterial({
      color: 0xE2E8F0,
      metalness: 0.95,
      roughness: 0.1,
    });

    const chassisMat = new THREE.MeshStandardMaterial({
      color: 0x1E293B,
      metalness: 0.8,
      roughness: 0.3,
    });

    const trailerMat = new THREE.MeshStandardMaterial({
      color: 0x172134,
      metalness: 0.35,
      roughness: 0.25,
    });

    const cabinMat = new THREE.MeshStandardMaterial({
      color: 0x1E3A8A, // Deep Cobalt Navy
      metalness: 0.65,
      roughness: 0.2,
    });

    const stripeAccentMat = new THREE.MeshBasicMaterial({ color: 0x315EFB });
    const tealAccentMat = new THREE.MeshBasicMaterial({ color: 0x0F9D91 });
    const headlightMat = new THREE.MeshBasicMaterial({ color: 0xE0F2FE });
    const taillightMat = new THREE.MeshBasicMaterial({ color: 0xEF4444 });
    const glassMat = new THREE.MeshStandardMaterial({
      color: 0x0F172A,
      roughness: 0.05,
      metalness: 0.95,
      transparent: true,
      opacity: 0.88,
    });

    const tireMat = new THREE.MeshStandardMaterial({
      color: 0x0A0F1D,
      roughness: 0.85,
    });

    // 4. Commercial Heavy Truck Model
    const truckGroup = new THREE.Group();

    // Chassis Beam
    const chassisGeo = new THREE.BoxGeometry(1.65, 0.24, 6.4);
    const chassis = new THREE.Mesh(chassisGeo, chassisMat);
    chassis.position.set(0, 0.52, 0);
    chassis.castShadow = true;
    truckGroup.add(chassis);

    // Fuel Tanks (Chrome cylinders on flanks)
    const tankGeo = new THREE.CylinderGeometry(0.28, 0.28, 1.6, 16);
    const leftTank = new THREE.Mesh(tankGeo, chromeMat);
    leftTank.rotation.x = Math.PI / 2;
    leftTank.position.set(-0.95, 0.52, 0.4);
    truckGroup.add(leftTank);

    const rightTank = new THREE.Mesh(tankGeo, chromeMat);
    rightTank.rotation.x = Math.PI / 2;
    rightTank.position.set(0.95, 0.52, 0.4);
    truckGroup.add(rightTank);

    // Cargo Trailer (Container)
    const trailerGeo = new THREE.BoxGeometry(1.7, 1.85, 4.4);
    const trailer = new THREE.Mesh(trailerGeo, trailerMat);
    trailer.position.set(0, 1.6, -0.95);
    trailer.castShadow = true;
    truckGroup.add(trailer);

    // Dynamic Fleet Branding Stripe on Container
    const stripeGeo = new THREE.BoxGeometry(1.72, 0.12, 4.42);
    const stripe = new THREE.Mesh(stripeGeo, stripeAccentMat);
    stripe.position.set(0, 1.6, -0.95);
    truckGroup.add(stripe);

    const subStripeGeo = new THREE.BoxGeometry(1.72, 0.03, 4.42);
    const subStripe = new THREE.Mesh(subStripeGeo, tealAccentMat);
    subStripe.position.set(0, 1.48, -0.95);
    truckGroup.add(subStripe);

    // Truck Cabin
    const cabinGeo = new THREE.BoxGeometry(1.58, 1.55, 1.7);
    const cabin = new THREE.Mesh(cabinGeo, cabinMat);
    cabin.position.set(0, 1.46, 2.2);
    cabin.castShadow = true;
    truckGroup.add(cabin);

    // Aerodynamic Roof Fairing / Deflector
    const roofFairingGeo = new THREE.BoxGeometry(1.54, 0.35, 1.2);
    const roofFairing = new THREE.Mesh(roofFairingGeo, cabinMat);
    roofFairing.position.set(0, 2.38, 2.0);
    truckGroup.add(roofFairing);

    // Windshield
    const windshieldGeo = new THREE.BoxGeometry(1.42, 0.6, 0.15);
    const windshield = new THREE.Mesh(windshieldGeo, glassMat);
    windshield.position.set(0, 1.75, 3.02);
    windshield.rotation.x = -0.12;
    truckGroup.add(windshield);

    // Front Chrome Grille
    const grilleGeo = new THREE.BoxGeometry(1.2, 0.65, 0.08);
    const grille = new THREE.Mesh(grilleGeo, chromeMat);
    grille.position.set(0, 0.95, 3.05);
    truckGroup.add(grille);

    // Dual Chrome Vertical Exhaust Stacks
    const pipeGeo = new THREE.CylinderGeometry(0.06, 0.06, 1.9, 12);
    const leftPipe = new THREE.Mesh(pipeGeo, chromeMat);
    leftPipe.position.set(-0.76, 2.1, 1.35);
    truckGroup.add(leftPipe);

    const rightPipe = new THREE.Mesh(pipeGeo, chromeMat);
    rightPipe.position.set(0.76, 2.1, 1.35);
    truckGroup.add(rightPipe);

    // Side Mirrors
    const mirrorArmGeo = new THREE.BoxGeometry(0.25, 0.04, 0.04);
    const mirrorHeadGeo = new THREE.BoxGeometry(0.06, 0.35, 0.16);

    const leftArm = new THREE.Mesh(mirrorArmGeo, chromeMat);
    leftArm.position.set(-0.9, 1.65, 2.7);
    truckGroup.add(leftArm);

    const leftHead = new THREE.Mesh(mirrorHeadGeo, chromeMat);
    leftHead.position.set(-1.02, 1.65, 2.7);
    truckGroup.add(leftHead);

    const rightArm = new THREE.Mesh(mirrorArmGeo, chromeMat);
    rightArm.position.set(0.9, 1.65, 2.7);
    truckGroup.add(rightArm);

    const rightHead = new THREE.Mesh(mirrorHeadGeo, chromeMat);
    rightHead.position.set(1.02, 1.65, 2.7);
    truckGroup.add(rightHead);

    // Headlights
    const lightGeo = new THREE.BoxGeometry(0.3, 0.14, 0.1);
    const hlLeft = new THREE.Mesh(lightGeo, headlightMat);
    hlLeft.position.set(-0.54, 0.88, 3.06);
    truckGroup.add(hlLeft);

    const hlRight = new THREE.Mesh(lightGeo, headlightMat);
    hlRight.position.set(0.54, 0.88, 3.06);
    truckGroup.add(hlRight);

    // Taillights
    const tlLeft = new THREE.Mesh(lightGeo, taillightMat);
    tlLeft.position.set(-0.64, 0.68, -3.16);
    truckGroup.add(tlLeft);

    const tlRight = new THREE.Mesh(lightGeo, taillightMat);
    tlRight.position.set(0.64, 0.68, -3.16);
    truckGroup.add(tlRight);

    // Wheels Construction (Triple Axle Heavy Commercial)
    const wheelGeo = new THREE.CylinderGeometry(0.4, 0.4, 0.3, 24);
    const hubGeo = new THREE.CylinderGeometry(0.22, 0.22, 0.32, 16);

    const wheelPositions = [
      [-0.88, 0.4, 2.1], [0.88, 0.4, 2.1],       // Steering Front
      [-0.88, 0.4, -1.8], [0.88, 0.4, -1.8],     // Tandem Drive 1
      [-0.88, 0.4, -2.65], [0.88, 0.4, -2.65],   // Tandem Drive 2
    ];

    const wheels = [];
    wheelPositions.forEach(([x, y, z]) => {
      const wGroup = new THREE.Group();
      const tire = new THREE.Mesh(wheelGeo, tireMat);
      tire.rotation.z = Math.PI / 2;
      wGroup.add(tire);

      const hub = new THREE.Mesh(hubGeo, chromeMat);
      hub.rotation.z = Math.PI / 2;
      wGroup.add(hub);

      wGroup.position.set(x, y, z);
      truckGroup.add(wGroup);
      wheels.push(wGroup);
    });

    scene.add(truckGroup);

    // 5. Endless Highway with moving road markers
    const roadGeo = new THREE.PlaneGeometry(9, 48);
    const roadMat = new THREE.MeshStandardMaterial({
      color: 0x0A0F1D,
      roughness: 0.95,
      metalness: 0.1,
    });
    const road = new THREE.Mesh(roadGeo, roadMat);
    road.rotation.x = -Math.PI / 2;
    road.position.set(0, 0, 0);
    road.receiveShadow = true;
    scene.add(road);

    // Road Shoulder Lines (Continuous clean white borders)
    const shoulderGeo = new THREE.PlaneGeometry(0.08, 48);
    const shoulderMat = new THREE.MeshBasicMaterial({ color: 0x475569 });

    const leftShoulder = new THREE.Mesh(shoulderGeo, shoulderMat);
    leftShoulder.rotation.x = -Math.PI / 2;
    leftShoulder.position.set(-3.2, 0.01, 0);
    scene.add(leftShoulder);

    const rightShoulder = new THREE.Mesh(shoulderGeo, shoulderMat);
    rightShoulder.rotation.x = -Math.PI / 2;
    rightShoulder.position.set(3.2, 0.01, 0);
    scene.add(rightShoulder);

    // Moving Center Dashed Lines
    const dashCount = 16;
    const dashes = [];
    const dashGeo = new THREE.PlaneGeometry(0.18, 1.5);
    const dashMat = new THREE.MeshBasicMaterial({ color: 0x315EFB, transparent: true, opacity: 0.85 });

    for (let i = 0; i < dashCount; i++) {
      const dash = new THREE.Mesh(dashGeo, dashMat);
      dash.rotation.x = -Math.PI / 2;
      dash.position.set(0, 0.02, (i * 3.0) - 22);
      scene.add(dash);
      dashes.push(dash);
    }

    // 6. Subtle Highway Speed Particles (Simulating atmospheric depth)
    const particleCount = 80;
    const particleGeo = new THREE.BufferGeometry();
    const particlePositions = new Float32Array(particleCount * 3);

    for (let i = 0; i < particleCount; i++) {
      particlePositions[i * 3] = (Math.random() - 0.5) * 14;
      particlePositions[i * 3 + 1] = Math.random() * 5 + 0.5;
      particlePositions[i * 3 + 2] = (Math.random() - 0.5) * 30;
    }

    particleGeo.setAttribute('position', new THREE.BufferAttribute(particlePositions, 3));
    const particleMat = new THREE.PointsMaterial({
      color: 0x315EFB,
      size: 0.05,
      transparent: true,
      opacity: 0.45,
    });
    const particles = new THREE.Points(particleGeo, particleMat);
    scene.add(particles);

    // 7. Interactive Mouse Parallax (Smooth & Restrained)
    let targetRotationX = 0;
    let targetRotationY = -0.32;
    let mouseX = 0;
    let mouseY = 0;

    const handleMouseMove = (e) => {
      const rect = container.getBoundingClientRect();
      mouseX = ((e.clientX - rect.left) / rect.width) * 2 - 1;
      mouseY = -(((e.clientY - rect.top) / rect.height) * 2 - 1);
      targetRotationY = -0.32 + mouseX * 0.22;
      targetRotationX = mouseY * 0.12;
    };

    container.addEventListener('mousemove', handleMouseMove);

    // 8. Animation Loop
    let lastTime = performance.now();
    let startTime = performance.now();
    let animId;

    const animate = () => {
      animId = requestAnimationFrame(animate);
      const currentTime = performance.now();
      const delta = (currentTime - lastTime) / 1000;
      const elapsed = (currentTime - startTime) / 1000;
      lastTime = currentTime;

      // Subtle suspension breath
      truckGroup.position.y = Math.sin(elapsed * 9) * 0.018;

      // Eased mouse rotation
      truckGroup.rotation.y += (targetRotationY - truckGroup.rotation.y) * 0.05;
      truckGroup.rotation.x += (targetRotationX - truckGroup.rotation.x) * 0.05;

      // Rotate wheels with forward speed
      wheels.forEach((w) => {
        w.children[0].rotation.x += delta * 14;
      });

      // Move highway dashes
      dashes.forEach((dash) => {
        dash.position.z -= delta * 15;
        if (dash.position.z < -22) {
          dash.position.z += dashCount * 3.0;
        }
      });

      // Move atmospheric particles
      const pPos = particleGeo.attributes.position.array;
      for (let i = 0; i < particleCount; i++) {
        pPos[i * 3 + 2] -= delta * 12;
        if (pPos[i * 3 + 2] < -15) {
          pPos[i * 3 + 2] = 15;
        }
      }
      particleGeo.attributes.position.needsUpdate = true;

      renderer.render(scene, camera);
    };

    animate();

    // 9. Resize Handling
    const handleResize = () => {
      if (!container) return;
      const w = container.clientWidth;
      const h = container.clientHeight;
      camera.aspect = w / h;
      camera.updateProjectionMatrix();
      renderer.setSize(w, h);
    };

    window.addEventListener('resize', handleResize);

    // 10. Cleanup
    return () => {
      cancelAnimationFrame(animId);
      window.removeEventListener('resize', handleResize);
      container.removeEventListener('mousemove', handleMouseMove);
      if (renderer.domElement && container.contains(renderer.domElement)) {
        container.removeChild(renderer.domElement);
      }
      renderer.dispose();
    };
  }, []);

  return (
    <div
      ref={mountRef}
      style={{
        width: '100%',
        height: '100%',
        minHeight: '440px',
        position: 'relative',
        display: 'flex',
        alignItems: 'center',
        justifyContent: 'center',
      }}
    />
  );
};

export default Truck3DCanvas;
