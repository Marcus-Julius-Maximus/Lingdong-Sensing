
const ICONS = {
    pet: './mapicon/pet-collar.png',
    user: './mapicon/target.png',
    eyeOpen: './mapicon/eye.png',
    eyeClose: './mapicon/hidden.png',
};


window.isUserVisible = localStorage.getItem('userPosVisible') !== 'false';

function createControlUI() {
    if (document.getElementById('map-controls')) return;

    const controlContainer = document.createElement('div');
    controlContainer.id = 'map-controls';
    controlContainer.style.cssText = `
        position: absolute;
        bottom: 30px;
        right: 15px;
        z-index: 9999;
        display: flex;
        flex-direction: column;
        gap: 12px;
    `;

    const btnStyle = `
        width: 48px; height: 48px;
        border-radius: 12px; border: none;
        background: #ffffff;
        box-shadow: 0 4px 12px rgba(0,0,0,0.15);
        display: flex; align-items: center; justify-content: center;
        cursor: pointer;
        -webkit-tap-highlight-color: transparent;
        transition: all 0.2s ease;
    `;

    const iconStyle = `
        width: 26px; height: 26px;
        object-fit: contain; 
        display: block;
    `;

    controlContainer.innerHTML = `
        <div onclick="centerToPet()" style="${btnStyle}" title="宠物位置">
            <img src="${ICONS.pet}" style="${iconStyle}">
        </div>

        <div onclick="centerToUser()" style="${btnStyle}" title="我的位置">
            <img src="${ICONS.user}" style="${iconStyle}">
        </div>

        <div id="toggleUserBtn" onclick="toggleUserVisibility()" style="${btnStyle}">
            <img id="toggleIcon" style="${iconStyle}">
        </div>
    `;

    document.body.appendChild(controlContainer);

    window.applyUserVisibility();
}


window.centerToPet = function() {

    if (window.AMapStore && window.AMapStore.map && window.correctedCoords) {
        window.AMapStore.map.setCenter(window.correctedCoords);
        window.AMapStore.map.setZoom(16);
    } else {
        console.log("宠物坐标尚未同步");
    }
};

window.centerToUser = function() {
    if (window.userMarker && window.AMapStore.map) {
        window.AMapStore.map.setCenter(window.userMarker.getPosition());
        window.AMapStore.map.setZoom(16);
    } else {
        console.log("用户位置暂不可用");
    }
};


window.toggleUserVisibility = function() {
    window.isUserVisible = !window.isUserVisible;
    localStorage.setItem('userPosVisible', window.isUserVisible);
    window.applyUserVisibility();
};


window.applyUserVisibility = function() {
    if (window.userMarker) {
        if (window.isUserVisible) {
            window.userMarker.show();
        } else {
            window.userMarker.hide();
        }
    }


    const icon = document.getElementById('toggleIcon');
    if (icon) {
        icon.src = window.isUserVisible ? ICONS.eyeOpen : ICONS.eyeClose;

        icon.parentElement.style.opacity = window.isUserVisible ? '1' : '0.6';
    }
};

if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', createControlUI);
} else {
    createControlUI();
}